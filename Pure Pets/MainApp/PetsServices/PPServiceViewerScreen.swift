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
    @State private var requestTarget: PPServiceRequestTarget?
    @State private var serviceRequests: [PPServiceRequestItem] = []
    @State private var requestsListener: Any? = nil
    @State private var transitioningRequestID: String? = nil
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
        .sheet(item: $requestTarget) { target in
            PPServiceRequestComposerSheet(
                target: target,
                onSubmitted: { message in
                    requestTarget = nil
                    store.bannerMessage = message
                },
                onClose: { requestTarget = nil }
            )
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
        .onAppear {
            store.load()
            startRequestsListener()
        }
        .onDisappear {
            stopRequestsListener()
            store.stop()
        }
        .serviceViewerOnChange(of: store.snapshot?.serviceID ?? "") { _ in
            startRequestsListener()
        }
        .serviceViewerOnChange(of: scenePhase) { phase in
            if phase == .active {
                store.load()
                startRequestsListener()
            } else if phase == .background {
                stopRequestsListener()
                store.stop()
            }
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

    private func startRequestsListener() {
        stopRequestsListener()
        guard store.isSignedIn, let snapshot = store.snapshot, !snapshot.serviceID.isEmpty else {
            serviceRequests = []
            return
        }
        let currentUID = ServicesManager.sharedInstance().currentAuthenticatedUserID() ?? ""
        guard !currentUID.isEmpty else { return }
        let asProvider = (snapshot.ownerID == currentUID)
        requestsListener = ServicesManager.sharedInstance().listenServiceRequests(forServiceID: snapshot.serviceID, asProvider: asProvider) { rawItems, _ in
            self.serviceRequests = rawItems.compactMap { PPServiceRequestItem(dict: $0) }
        }
    }

    private func stopRequestsListener() {
        if let listener = requestsListener {
            ServicesManager.sharedInstance().stopServiceRequestsListener(listener)
            requestsListener = nil
        }
    }

    private func transitionRequest(_ req: PPServiceRequestItem, operation: String) {
        guard transitioningRequestID == nil else { return }
        transitioningRequestID = req.id
        let isAr = Language.isRTL()
        ServicesManager.sharedInstance().transitionServiceRequestID(req.id, operation: operation, expectedRevision: req.revision, reason: nil) { _, error in
            transitioningRequestID = nil
            if let error {
                store.bannerMessage = error.localizedDescription
            } else {
                store.bannerMessage = isAr ? "تم تحديث حالة الطلب بنجاح" : "Request status updated"
            }
        }
    }

    private func decision(_ snapshot: PPServiceViewerSnapshot, action: PPServiceContactAction,
                          inline: Bool) -> some View {
        let isAr = Language.isRTL()
        let currentUID = ServicesManager.sharedInstance().currentAuthenticatedUserID() ?? ""
        let isProvider = !currentUID.isEmpty && snapshot.ownerID == currentUID
        return VStack(alignment: .leading, spacing: PPSpace.base) {
            PPServiceViewerProvider(
                snapshot: snapshot, isLoading: store.isLoadingOwner, isSignedIn: store.isSignedIn,
                error: store.ownerError, inlineRetry: store.canRetryOwner && action != .retry,
                onRetry: store.retryOwner
            )
            if snapshot.isLive && store.isSignedIn && !isProvider && !currentUID.isEmpty {
                Button {
                    requestTarget = PPServiceRequestTarget(id: snapshot.serviceID, title: snapshot.title, ownerUID: currentUID)
                } label: {
                    Label(PPServiceViewerL10n.text("service_request_title"), systemImage: "calendar.badge.plus")
                        .font(PPAccessoryTypography.bodyBold)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(Color.ppPrimary, in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
                }
                .buttonStyle(PPServiceViewerPressStyle())
            }
            if !serviceRequests.isEmpty {
                serviceRequestsSection(isProvider: isProvider, isAr: isAr)
            }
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

    private func serviceRequestsSection(isProvider: Bool, isAr: Bool) -> some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            Text(isAr ? "طلبات الخدمة" : "Service Requests")
                .font(PPAccessoryTypography.headline)
                .foregroundStyle(Color.ppTextPrimary)
                .accessibilityAddTraits(.isHeader)
            ForEach(serviceRequests) { req in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(req.localizedStatus(isArabic: isAr))
                            .font(PPAccessoryTypography.calloutBold)
                            .foregroundStyle(Color.ppPrimary)
                        Spacer()
                        Text("#\(String(req.id.prefix(6)))")
                            .font(PPAccessoryTypography.callout)
                            .foregroundStyle(Color.ppTextSecondary)
                    }
                    if !req.petName.isEmpty {
                        Text((isAr ? "الأليف: " : "Pet: ") + req.petName)
                            .font(PPAccessoryTypography.callout)
                            .foregroundStyle(Color.ppTextPrimary)
                    }
                    if !req.notes.isEmpty {
                        Text(req.notes)
                            .font(PPAccessoryTypography.callout)
                            .foregroundStyle(Color.ppTextSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    requestActionButtons(for: req, isProvider: isProvider, isAr: isAr)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
            }
        }
    }

    @ViewBuilder
    private func requestActionButtons(for req: PPServiceRequestItem, isProvider: Bool, isAr: Bool) -> some View {
        let busy = (transitioningRequestID == req.id)
        if isProvider {
            if req.status == "requested" {
                HStack(spacing: 8) {
                    Button {
                        transitionRequest(req, operation: "accept")
                    } label: {
                        Text(isAr ? "قبول" : "Accept")
                            .font(PPAccessoryTypography.calloutBold)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(Color.ppPrimary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .disabled(busy)
                    Button {
                        transitionRequest(req, operation: "decline")
                    } label: {
                        Text(isAr ? "رفض" : "Decline")
                            .font(PPAccessoryTypography.calloutBold)
                            .foregroundStyle(.red)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(Color.red.opacity(0.1), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .disabled(busy)
                }
            } else if req.status == "accepted" {
                Button {
                    transitionRequest(req, operation: "start")
                } label: {
                    Text(isAr ? "بدء الخدمة" : "Start Service")
                        .font(PPAccessoryTypography.calloutBold)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Color.ppPrimary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .disabled(busy)
            } else if req.status == "in_progress" {
                Button {
                    transitionRequest(req, operation: "complete")
                } label: {
                    Text(isAr ? "إكمال الخدمة" : "Complete Service")
                        .font(PPAccessoryTypography.calloutBold)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Color.green, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .disabled(busy)
            }
        } else {
            if req.status == "requested" || req.status == "accepted" {
                Button {
                    transitionRequest(req, operation: "cancel_by_customer")
                } label: {
                    Text(isAr ? "إلغاء الطلب" : "Cancel Request")
                        .font(PPAccessoryTypography.calloutBold)
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Color.red.opacity(0.1), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .disabled(busy)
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

private struct PPServiceRequestItem: Identifiable {
    let id: String
    let status: String
    let revision: Int
    let petName: String
    let notes: String

    init?(dict: [String: Any]) {
        guard let id = dict["requestId"] as? String, !id.isEmpty else { return nil }
        self.id = id
        self.status = (dict["status"] as? String) ?? "requested"
        self.revision = (dict["revision"] as? NSNumber)?.intValue ?? 1
        self.petName = (dict["petName"] as? String) ?? ""
        self.notes = (dict["notes"] as? String) ?? ""
    }

    func localizedStatus(isArabic: Bool) -> String {
        switch status {
        case "requested": return isArabic ? "قيد الانتظار" : "Requested"
        case "accepted": return isArabic ? "مقبول" : "Accepted"
        case "declined": return isArabic ? "مرفوض" : "Declined"
        case "in_progress": return isArabic ? "قيد التنفيذ" : "In Progress"
        case "completed": return isArabic ? "مكتمل" : "Completed"
        case "cancelled_by_customer": return isArabic ? "ملغى من العميل" : "Cancelled by Customer"
        case "cancelled_by_provider": return isArabic ? "ملغى من المزود" : "Cancelled by Provider"
        case "disputed": return isArabic ? "نزاع مفتوح" : "Disputed"
        case "cancelled_by_admin": return isArabic ? "ملغى من الإدارة" : "Cancelled by Admin"
        default: return status
        }
    }
}

private struct PPServiceRequestTarget: Identifiable {
    let id: String
    let title: String
    let ownerUID: String
}

@available(iOS 15.0, *)
private struct PPServiceRequestComposerSheet: View {
    let target: PPServiceRequestTarget
    let onSubmitted: (String) -> Void
    let onClose: () -> Void

    private struct Submission {
        let commandID = UUID().uuidString
        let petName: String
        let notes: String
    }
    @State private var lastSubmission: Submission?
    @State private var petName = ""
    @State private var notes = ""
    @State private var submitting = false
    @State private var errorText: String?
    @AccessibilityFocusState private var errorFocused: Bool

    var body: some View {
        NavigationView {
            Form {
                Section {
                    Text(target.title).font(PPAccessoryTypography.headline)
                    TextField(PPServiceViewerL10n.text("service_request_pet"), text: $petName)
                        .font(PPAccessoryTypography.body)
                    TextField(PPServiceViewerL10n.text("service_request_notes"), text: $notes)
                        .font(PPAccessoryTypography.body)
                }
                .disabled(submitting)
                if let errorText {
                    Section {
                        Label(errorText, systemImage: "exclamationmark.circle")
                            .foregroundStyle(.red)
                            .font(PPAccessoryTypography.callout)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityFocused($errorFocused)
                    }
                }
                Section {
                    Button(action: submit) {
                        HStack(spacing: 8) {
                            if submitting { ProgressView().tint(.white) }
                            Text(PPServiceViewerL10n.text(submitting ? "service_request_sending" :
                                (errorText == nil ? "service_request_submit" : "service_request_retry")))
                                .font(PPAccessoryTypography.bodyBold)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .disabled(submitting)
                    .listRowBackground(Color.ppPrimary)
                    .foregroundStyle(.white)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(PPServiceViewerL10n.text("service_request_title")).font(PPAccessoryTypography.title)
                        .accessibilityAddTraits(.isHeader)
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button(action: onClose) {
                        Text(PPServiceViewerL10n.text("Cancel")).font(PPAccessoryTypography.bodyBold)
                    }
                    .disabled(submitting)
                }
            }
        }
        .navigationViewStyle(.stack)
        .interactiveDismissDisabled(submitting)
    }

    private func showError(_ message: String) {
        errorText = message
        errorFocused = true
    }

    private func submit() {
        guard !submitting else { return }
        let manager = ServicesManager.sharedInstance()
        guard manager.currentAuthenticatedUserID() == target.ownerUID else {
            showError(PPServiceViewerL10n.text("service_request_account_changed"))
            return
        }
        let pet = petName.trimmingCharacters(in: .whitespacesAndNewlines)
        let message = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        guard pet.utf16.count <= 120, message.utf16.count <= 1000 else {
            showError(PPServiceViewerL10n.text("service_request_input_length"))
            return
        }

        let attempt: Submission
        if let lastSubmission, lastSubmission.petName == pet, lastSubmission.notes == message {
            attempt = lastSubmission
        } else {
            attempt = Submission(petName: pet, notes: message)
            lastSubmission = attempt
        }
        submitting = true
        errorText = nil
        manager.createServiceRequest(forServiceID: target.id, petName: attempt.petName, notes: attempt.notes,
                                     commandID: attempt.commandID) { requestID, error in
            submitting = false
            if let error {
                showError(error.localizedDescription)
            } else if let requestID, !requestID.isEmpty {
                onSubmitted(PPServiceViewerL10n.text("service_request_sent"))
            } else {
                showError(PPServiceViewerL10n.text("service_request_failed"))
            }
        }
    }
}
