import SwiftUI
import UIKit
import FirebaseAuth
import FirebaseFirestore
import FirebaseFunctions
import CryptoKit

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
    @State private var requestGeneration = UUID()
    @State private var requestReadError: NSError?
    @State private var requestsLoading = false
    @State private var receiptID: String?
    @State private var requestsListener: Any? = nil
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
                onSubmitted: { requestID in
                    guard store.actorID == target.ownerUID, store.snapshot?.serviceID == target.id,
                          store.snapshot?.ownerID == target.providerUID, requestTarget?.id == target.id else { return }
                    receiptID = requestID
                    requestTarget = nil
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
            requestTarget = nil
            receiptID = nil
            startRequestsListener()
        }
        .serviceViewerOnChange(of: store.actorID ?? "") { _ in
            requestTarget = nil
            receiptID = nil
            startRequestsListener()
        }
        .serviceViewerOnChange(of: store.snapshot?.ownerID ?? "") { _ in
            requestTarget = nil
            receiptID = nil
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
        if store.isOpeningProviderChat { return .openingChat }
        if store.isLoadingOwner { return .loading }
        if store.canRetryOwner { return .retry }
        return store.canChatWithProvider ? .chat : .none
    }

    private func actionBar(_ snapshot: PPServiceViewerSnapshot, action: PPServiceContactAction,
                           inline: Bool) -> some View {
        PPServiceViewerActionBar(snapshot: snapshot, action: action, inline: inline) {
            if action == .retry { store.retryOwner() }
            else { store.chatWithProvider() }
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
        serviceRequests = []
        requestReadError = nil
        requestsLoading = false
        let token = requestGeneration
        guard store.isSignedIn, let snapshot = store.snapshot, !snapshot.serviceID.isEmpty else {
            serviceRequests = []
            return
        }
        let currentUID = ServicesManager.sharedInstance().currentAuthenticatedUserID() ?? ""
        guard !currentUID.isEmpty else { return }
        requestsLoading = true
        let asProvider = (snapshot.ownerID == currentUID)
        requestsListener = ServicesManager.sharedInstance().listenServiceRequests(forServiceID: snapshot.serviceID, asProvider: asProvider) { rawItems, error in
            guard requestGeneration == token, store.actorID == currentUID else { return }
            requestsLoading = false
            requestReadError = error as NSError?
            self.serviceRequests = rawItems.compactMap { PPServiceRequestItem(dict: $0) }
        }
    }

    private func stopRequestsListener() {
        requestGeneration = UUID()
        if let listener = requestsListener {
            ServicesManager.sharedInstance().stopServiceRequestsListener(listener)
            requestsListener = nil
        }
    }

    private func decision(_ snapshot: PPServiceViewerSnapshot, action: PPServiceContactAction,
                          inline: Bool) -> some View {
        let currentUID = ServicesManager.sharedInstance().currentAuthenticatedUserID() ?? ""
        let isProvider = !currentUID.isEmpty && snapshot.ownerID == currentUID
        let activeReceipt = isProvider ? nil : receiptID
        let otherRequests = serviceRequests.filter { $0.id != activeReceipt }
        return VStack(alignment: .leading, spacing: PPSpace.base) {
            PPServiceViewerProvider(
                snapshot: snapshot, isLoading: store.isLoadingOwner, isSignedIn: store.isSignedIn,
                error: store.ownerError, inlineRetry: store.canRetryOwner && action != .retry,
                onRetry: store.retryOwner
            )
            if let activeReceipt {
                PPServiceReceipt(id: activeReceipt, title: snapshot.title,
                                 request: serviceRequests.first { $0.id == activeReceipt },
                                 onDone: { receiptID = nil })
                    .id(activeReceipt)
            } else if snapshot.isLive && store.isSignedIn && store.actorID == currentUID &&
                        !isProvider && !currentUID.isEmpty && !snapshot.ownerID.isEmpty {
                requestEntry(snapshot, uid: currentUID)
            }
            if requestsLoading {
                ProgressView(PPServiceViewerL10n.text("svc_requests"))
            } else if let requestReadError,
                      isProvider || store.requestAccount == .verifyOnServer ||
                      requestReadError.domain != "ServicesManager" ||
                      requestReadError.code != FirestoreErrorCode.permissionDenied.rawValue {
                PPServiceViewerRecovery(message: PPServiceViewerL10n.text("svc_unavailable"), action: startRequestsListener)
            } else if !otherRequests.isEmpty {
                serviceRequestsSection(otherRequests, isProvider: isProvider, hasReceipt: activeReceipt != nil)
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

    @ViewBuilder
    private func requestEntry(_ snapshot: PPServiceViewerSnapshot, uid: String) -> some View {
        switch store.requestAccount {
        case .checking:
            if !requestsLoading {
                ProgressView().accessibilityLabel(PPServiceViewerL10n.text("Loading"))
                    .frame(maxWidth: .infinity, minHeight: 48)
            }
        case .staff:
            HStack(alignment: .firstTextBaseline, spacing: PPSpace.md) {
                Image(systemName: "person.crop.circle")
                    .foregroundStyle(Color.ppAccentText).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: PPSpace.sm) {
                    Text(PPServiceViewerL10n.text("svc_customer_required"))
                        .font(PPAccessoryTypography.headline)
                    Text(PPServiceViewerL10n.text("svc_staff_booking_hint"))
                        .font(PPAccessoryTypography.body).foregroundStyle(Color.ppTextSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(PPSpace.base)
            .background(Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
            .accessibilityElement(children: .combine)
        case .verifyOnServer:
            Button {
                guard store.requestAccount == .verifyOnServer, store.actorID == uid,
                      ServicesManager.sharedInstance().currentAuthenticatedUserID() == uid else { return }
                requestTarget = PPServiceRequestTarget(snapshot: snapshot, ownerUID: uid)
            } label: {
                Label(PPServiceViewerL10n.text("service_request_title"), systemImage: "calendar.badge.plus")
                    .font(PPAccessoryTypography.bodyBold)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(Color.ppPrimary, in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
            }
            .buttonStyle(PPServiceViewerPressStyle())
        }
    }

    private func serviceRequestsSection(_ items: [PPServiceRequestItem], isProvider: Bool, hasReceipt: Bool) -> some View {
        VStack(alignment: .leading, spacing: PPSpace.md) {
            Text(PPServiceViewerL10n.text(hasReceipt ? "svc_other_requests" : "svc_requests"))
                .font(PPAccessoryTypography.headline)
                .foregroundStyle(Color.ppTextPrimary)
                .accessibilityAddTraits(.isHeader)
            ForEach(items) { req in
                PPServiceRequestRow(request: req, provider: isProvider)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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

// One request projection for the service viewer, focused history and Orders.
struct PPServiceRequestItem: Identifiable {
    let id: String
    let title: String
    let category: String
    let business: String
    let customer: String
    let outcome: String
    let preferred: Date?
    let price: String
    let updated: Date?
    let status: String
    let revision: Int
    let petName: String
    let notes: String

    init?(dict: [String: Any]) {
        guard let id = dict["requestId"] as? String, !id.isEmpty else { return nil }
        self.id = id
        title = dict["serviceTitle"] as? String ?? ""
        category = dict["serviceCategory"] as? String ?? ""
        business = dict["providerName"] as? String ?? ""
        customer = dict["customerName"] as? String ?? ""
        outcome = [dict["resolutionNote"], dict["disputeReason"], dict["statusReason"]]
            .compactMap { $0 as? String }.first { !$0.isEmpty } ?? ""
        preferred = (dict["preferredDateMs"] as? NSNumber).flatMap { $0.doubleValue > 0 ? Date(timeIntervalSince1970: $0.doubleValue / 1000) : nil }
        updated = (dict["updatedAtMs"] as? NSNumber).flatMap { $0.doubleValue > 0 ? Date(timeIntervalSince1970: $0.doubleValue / 1000) : nil }
        let amount = (dict["quotedPrice"] as? NSNumber)?.doubleValue ?? 0
        price = amount.isFinite && amount > 0
            ? amount.formatted(.currency(code: dict["currency"] as? String ?? "QAR").locale(PPServiceViewerL10n.locale)) : ""
        self.status = (dict["status"] as? String) ?? "unknown"
        self.revision = (dict["revision"] as? NSNumber)?.intValue ?? 1
        self.petName = (dict["petName"] as? String) ?? ""
        self.notes = (dict["notes"] as? String) ?? ""
    }

    var historyStatus: String {
        Self.historyStatusTitle(status)
    }

    static func historyStatusTitle(_ status: String) -> String {
        // Other svc_* keys are actions or price messages, not lifecycle states.
        switch status {
        case "requested", "accepted", "in_progress", "completed", "declined", "disputed",
             "cancelled_by_customer", "cancelled_by_provider", "cancelled_by_admin":
            return PPServiceViewerL10n.text("svc_" + status)
        default:
            return PPServiceViewerL10n.text("Unknown")
        }
    }

    func actions(provider: Bool) -> [String] {
        if provider {
            switch status {
            case "requested": return ["accept","decline"]
            case "accepted": return ["start","cancel_by_provider","dispute"]
            case "in_progress": return ["complete","cancel_by_provider","dispute"]
            case "completed": return ["dispute"]
            default: return []
            }
        }
        switch status {
        case "requested": return ["cancel_by_customer"]
        case "accepted": return ["cancel_by_customer","dispute"]
        case "in_progress", "completed": return ["dispute"]
        default: return []
        }
    }
}

@available(iOS 15.0, *)
private extension View {
    func requestSurface() -> some View {
        let shape = RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous)
        return frame(maxWidth: .infinity, alignment: .leading)
            .padding(PPSpace.base)
            .background(Color.ppSurface, in: shape)
            .overlay(shape.strokeBorder(Color.ppBorder, lineWidth: 1).allowsHitTesting(false))
            .foregroundStyle(Color.ppTextPrimary)
            .font(PPAccessoryTypography.body)
            .multilineTextAlignment(.leading)
    }

    func requestLink(primary: Bool = false) -> some View {
        font(PPAccessoryTypography.bodyBold)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, PPSpace.md)
            .padding(.vertical, PPSpace.sm)
            .frame(maxWidth: .infinity, minHeight: 48)
            .foregroundStyle(primary ? Color.white : Color.ppAccentText)
            .background(primary ? Color.ppPrimary : Color.ppSoftRose,
                        in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
            .contentShape(Rectangle())
    }
}

@available(iOS 15.0, *)
private struct PPServiceReceipt: View {
    let id: String
    let title: String
    let request: PPServiceRequestItem?
    let onDone: () -> Void
    @State private var submitting = false

    var body: some View {
        VStack(alignment: .leading, spacing: PPSpace.md) {
            HStack(alignment: .firstTextBaseline, spacing: PPSpace.md) {
                PPRequestStatus(status: request?.status, receipt: true)
                Spacer(minLength: 0)
                Button(action: onDone) {
                    Text(PPServiceViewerL10n.text("svc_done"))
                        .font(PPAccessoryTypography.bodyBold)
                        .foregroundStyle(Color.ppAccentText)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PPServiceViewerPressStyle())
                .disabled(submitting)
                .opacity(submitting ? 0.45 : 1)
            }
            if let request {
                PPRequestFacts(request: request, provider: false, detail: false)
            } else {
                // The create receipt can precede the list snapshot. Never borrow
                // the quote, state or actions of another booking for this service.
                Text(title).font(PPAccessoryTypography.title).accessibilityAddTraits(.isHeader)
                PPRequestReference(id: id)
            }
            PPCustomerRequestsEntry(focusID: id)
                .disabled(submitting)
                .opacity(submitting ? 0.45 : 1)
            if let request {
                PPRequestActions(request: request, provider: false, onBusy: { submitting = $0 })
            }
        }
        .requestSurface()
        .accessibilityIdentifier("service.request.receipt")
    }
}

@available(iOS 15.0, *)
private struct PPRequestStatus: View {
    let status: String?
    var receipt = false

    private var symbol: String {
        switch status {
        case "requested": return "clock.fill"
        case "accepted", "completed", nil: return "checkmark.circle.fill"
        case "in_progress": return "pawprint.fill"
        case "declined", "cancelled_by_admin", "cancelled_by_customer", "cancelled_by_provider":
            return "xmark.circle.fill"
        case "disputed": return "exclamationmark.bubble.fill"
        default: return "info.circle.fill"
        }
    }

    private var label: String {
        guard let status else { return PPServiceViewerL10n.text("service_request_sent") }
        if receipt && status == "requested" { return PPServiceViewerL10n.text("svc_received") }
        return PPServiceRequestItem.historyStatusTitle(status)
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: PPSpace.sm) {
            Image(systemName: symbol).accessibilityHidden(true)
            Text(label).fixedSize(horizontal: false, vertical: true)
        }
        .font(PPAccessoryTypography.bodyBold)
        .foregroundStyle(Color.ppAccentText)
        .accessibilityElement(children: .combine)
    }
}

@available(iOS 15.0, *)
private struct PPRequestReference: View {
    let id: String
    var body: some View {
        Text(verbatim: "#" + String(id.suffix(8)))
            .font(PPAccessoryTypography.subheadlineBold)
            .environment(\.layoutDirection, .leftToRight)
            .textSelection(.enabled)
            .accessibilityLabel(PPServiceViewerL10n.text("svc_reference") + " " + String(id.suffix(8)))
    }
}

@available(iOS 15.0, *)
private struct PPRequestFacts: View {
    let request: PPServiceRequestItem
    let provider: Bool
    let detail: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: PPSpace.md) {
            heading
            let party = provider ? request.customer : request.business
            if !party.isEmpty {
                Label(party, systemImage: provider ? "person" : "building.2")
                    .font(PPAccessoryTypography.body)
                    .foregroundStyle(Color.ppTextSecondary)
                    .accessibilityLabel(PPServiceViewerL10n.text(provider ? "svc_customer" : "svc_provider") + " " + party)
            }
            Divider()
            if detail {
                fact("svc_price", request.price.isEmpty ? PPServiceViewerL10n.text("svc_unknown") : request.price)
            }
            if !request.petName.isEmpty { fact("svc_pet", request.petName) }
            if let date = request.preferred { fact("svc_time", PPServiceViewerL10n.startDate(date)) }
            if !request.notes.isEmpty {
                VStack(alignment: .leading, spacing: PPSpace.xs) {
                    Text(PPServiceViewerL10n.text("svc_notes"))
                        .font(PPAccessoryTypography.calloutBold).foregroundStyle(Color.ppTextSecondary)
                    Text(request.notes).font(PPAccessoryTypography.body)
                }
                .accessibilityElement(children: .combine)
            }
            if !request.outcome.isEmpty {
                Label(request.outcome, systemImage: "info.circle")
                    .font(PPAccessoryTypography.body)
                    .foregroundStyle(Color.ppTextPrimary)
            }
            if detail {
                if let date = request.updated { fact("svc_last_update", PPServiceViewerL10n.startDate(date)) }
                pair {
                    Text(PPServiceViewerL10n.text("svc_reference"))
                        .font(PPAccessoryTypography.subheadline).foregroundStyle(Color.ppTextSecondary)
                } value: {
                    PPRequestReference(id: request.id)
                }
            } else {
                pair {
                    if let date = request.updated {
                        Text(PPServiceViewerL10n.format("svc_updated_at", PPServiceViewerL10n.startDate(date)))
                            .font(PPAccessoryTypography.callout).foregroundStyle(Color.ppTextSecondary)
                    }
                } value: {
                    PPRequestReference(id: request.id)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var heading: some View {
        let title = Text(request.title.isEmpty ? PPServiceViewerL10n.text("svc_detail") : request.title)
            .font(PPAccessoryTypography.title)
            .accessibilityAddTraits(.isHeader)
        if detail || request.price.isEmpty {
            title
        } else {
            pair { title } value: {
                Text(request.price).font(PPAccessoryTypography.headline)
                    .accessibilityLabel(PPServiceViewerL10n.text("svc_price") + " " + request.price)
            }
        }
    }

    private func fact(_ key: String, _ content: String) -> some View {
        pair {
            Text(PPServiceViewerL10n.text(key))
                .font(PPAccessoryTypography.subheadline).foregroundStyle(Color.ppTextSecondary)
        } value: {
            Text(content).font(PPAccessoryTypography.bodyBold)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func pair<Title: View, Value: View>(@ViewBuilder title: () -> Title, @ViewBuilder value: () -> Value) -> some View {
        let vertical = VStack(alignment: .leading, spacing: PPSpace.xs) { title(); value() }
        if #available(iOS 16.0, *), typeSize < .xxLarge {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: PPSpace.sm) {
                    title().fixedSize(horizontal: true, vertical: true)
                    Spacer(minLength: 0)
                    value().fixedSize(horizontal: true, vertical: true)
                }
                vertical
            }
        } else {
            vertical
        }
    }
}

@available(iOS 15.0, *)
private struct PPServiceRequestRow: View {
    let request: PPServiceRequestItem
    let provider: Bool
    var detail = false
    var onBusy: (Bool) -> Void = { _ in }

    var body: some View {
        VStack(alignment: .leading, spacing: PPSpace.md) {
            PPRequestStatus(status: request.status)
            PPRequestFacts(request: request, provider: provider, detail: detail)
            PPRequestActions(request: request, provider: provider, onBusy: onBusy)
        }
        .requestSurface()
    }
}

@available(iOS 15.0, *)
private struct PPRequestActions: View {
    let request: PPServiceRequestItem
    let provider: Bool
    let onBusy: (Bool) -> Void
    @State private var action = ""
    @State private var revision = 0
    @State private var reason = ""
    @State private var busy = false
    @State private var revisionAdvanced = false
    @State private var failure: String?
    @AccessibilityFocusState private var errorFocus: Bool

    private var validReason: Bool {
        action != "dispute" || (reason.utf16.count <= 600 && !reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            if let failure {
                Label(failure, systemImage: "exclamationmark.circle")
                    .foregroundStyle(Color.ppError)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityFocused($errorFocus)
            }
            if busy {
                ProgressView(PPServiceViewerL10n.text("svc_pending"))
                    .tint(Color.ppPrimary).frame(maxWidth: .infinity, minHeight: 48)
            } else if action.isEmpty {
                ForEach(request.actions(provider: provider), id: \.self) { op in
                    Button {
                        action = op
                        revision = request.revision
                        failure = nil
                        reason = ""
                    } label: {
                        if isDestructive(op) {
                            Label(PPServiceViewerL10n.text("svc_" + op), systemImage: "xmark.circle")
                                .font(PPAccessoryTypography.bodyBold)
                                .foregroundStyle(Color.ppError)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .contentShape(Rectangle())
                        } else {
                            Text(PPServiceViewerL10n.text("svc_" + op))
                                .requestLink(primary: op != "dispute")
                        }
                    }
                    .buttonStyle(PPServiceViewerPressStyle())
                }
            } else {
                confirmation
            }
        }
        .serviceViewerOnChange(of: request.revision) { current in
            guard !action.isEmpty && current != revision else { return }
            if busy { revisionAdvanced = true } else { stale() }
        }
    }

    private func isDestructive(_ op: String) -> Bool {
        op == "cancel_by_customer" || op == "cancel_by_provider" || op == "decline"
    }

    private var confirmation: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            Divider()
            Text(PPServiceViewerL10n.format("svc_confirm_request",
                PPServiceViewerL10n.text("svc_" + action), "\u{2066}#" + String(request.id.suffix(8)) + "\u{2069}"))
                .font(PPAccessoryTypography.headline)
                .fixedSize(horizontal: false, vertical: true)
            if action == "dispute" {
                TextField(PPServiceViewerL10n.text("svc_reason"), text: $reason)
                    .font(PPAccessoryTypography.body)
                    .textFieldStyle(.roundedBorder)
                    .frame(minHeight: 44)
                if reason.utf16.count > 600 {
                    Text(PPServiceViewerL10n.text("svc_reason_limit"))
                        .font(PPAccessoryTypography.callout).foregroundStyle(Color.ppError)
                }
            }
            Button { action = ""; reason = ""; failure = nil } label: {
                Text(PPServiceViewerL10n.text("svc_back")).requestLink()
            }
            .buttonStyle(PPServiceViewerPressStyle())
            Button(role: isDestructive(action) ? .destructive : nil, action: confirm) {
                Text(PPServiceViewerL10n.text("svc_confirm") + " · " + PPServiceViewerL10n.text("svc_" + action))
                    .font(PPAccessoryTypography.bodyBold)
                    .foregroundStyle(isDestructive(action) ? Color.ppError : Color.ppAccentText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PPServiceViewerPressStyle())
            .disabled(!validReason)
            .opacity(validReason ? 1 : 0.45)
        }
    }

    private func stale() {
        action = ""
        failure = PPServiceViewerL10n.text("svc_stale")
        errorFocus = true
    }

    private func confirm() {
        guard !busy, validReason else { return }
        guard revision == request.revision, request.actions(provider: provider).contains(action) else {
            stale()
            return
        }
        busy = true
        onBusy(true)
        revisionAdvanced = false
        failure = nil
        ServicesManager.sharedInstance().transitionServiceRequestID(request.id, operation: action,
            expectedRevision: revision, reason: reason) { _, error in
            busy = false
            onBusy(false)
            if let issue = error as NSError?,
               revisionAdvanced || (issue.domain == "ServicesManager" && issue.code == FunctionsErrorCode.aborted.rawValue) {
                stale()
                return
            }
            failure = error?.localizedDescription
            if error == nil { action = "" } else { errorFocus = true }
        }
    }
}

@available(iOS 15.0, *)
struct PPCustomerRequestsEntry: View {
    private struct Presentation: Identifiable {
        let id = UUID()
        let focusID: String?
        let actorUID: String?
    }

    var focusID: String? = nil
    @State private var presentation: Presentation?

    var body: some View {
        Button {
            guard presentation == nil else { return }
            presentation = Presentation(focusID: focusID,
                                        actorUID: ServicesManager.sharedInstance().currentAuthenticatedUserID())
        } label: {
            Label(PPServiceViewerL10n.text(focusID == nil ? "svc_mine" : "svc_detail"), systemImage: "list.bullet.rectangle")
                .requestLink(primary: focusID != nil)
        }
        .buttonStyle(PPServiceViewerPressStyle())
        .sheet(item: $presentation) { target in
            PPCustomerRequestHistory(focusID: target.focusID, expectedActor: target.actorUID)
                .environment(\.layoutDirection, Language.isRTL() ? .rightToLeft : .leftToRight)
                .environment(\.locale, PPServiceViewerL10n.locale)
        }
    }
}

@available(iOS 15.0, *)
@objc(PPServiceRequestHistoryRouter)
@MainActor public final class PPServiceRequestHistoryRouter: NSObject {
    @objc(presentFrom:requestID:actorUID:)
    public static func present(from presenter: UIViewController, requestID: String?, actorUID: String) {
        guard let user = Auth.auth().currentUser, !user.isAnonymous, user.uid == actorUID,
              presenter.presentedViewController == nil else { return }
        let history = PPCustomerRequestHistory(focusID: requestID, expectedActor: actorUID)
            .environment(\.layoutDirection, Language.isRTL() ? .rightToLeft : .leftToRight)
            .environment(\.locale, PPServiceViewerL10n.locale)
        presenter.present(UIHostingController(rootView: history), animated: !UIAccessibility.isReduceMotionEnabled)
    }
}

@available(iOS 15.0, *)
private struct PPCustomerRequestHistory: View {
    let focusID: String?
    let expectedActor: String?
    @State private var showAll = false
    @Environment(\.dismiss) private var dismiss
    @State private var rows: [PPServiceRequestItem] = []
    @State private var listener: Any?
    @State private var authHandle: AuthStateDidChangeListenerHandle?
    @State private var error: String?
    @State private var limit = 30
    @State private var loading = true
    @State private var token = UUID()
    @State private var pendingIDs = Set<String>()
    @Environment(\.dynamicTypeSize) private var typeSize
    @AccessibilityFocusState private var titleFocused: Bool

    private var focused: Bool { focusID != nil && !showAll }

    var body: some View {
        VStack(spacing: 0) {
            if !typeSize.isAccessibilitySize { header }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: PPSpace.base) {
                    if typeSize.isAccessibilitySize { header }
                    if loading {
                        ProgressView(PPServiceViewerL10n.text("Loading"))
                            .frame(maxWidth: .infinity, minHeight: 96)
                    } else if let error {
                        PPServiceViewerRecovery(message: error, action: load)
                    } else if rows.isEmpty {
                        Label(PPServiceViewerL10n.text(focused ? "svc_missing_request" : "svc_empty"),
                              systemImage: "tray")
                            .fixedSize(horizontal: false, vertical: true)
                            .requestSurface()
                    }
                    ForEach(rows) { item in
                        PPServiceRequestRow(request: item, provider: false, detail: focused) { busy in
                            if busy { pendingIDs.insert(item.id) } else { pendingIDs.remove(item.id) }
                        }
                    }
                    if focused {
                        Button {
                            showAll = true
                            load()
                            titleFocused = true
                        } label: {
                            Label(PPServiceViewerL10n.text("svc_mine"), systemImage: "list.bullet.rectangle")
                                .requestLink()
                        }
                        .buttonStyle(PPServiceViewerPressStyle())
                        .disabled(!pendingIDs.isEmpty)
                        .opacity(pendingIDs.isEmpty ? 1 : 0.45)
                    } else if !loading && error == nil && rows.count >= limit {
                        Button { limit += 30; load() } label: {
                            Text(PPServiceViewerL10n.text("svc_more")).requestLink()
                        }
                        .buttonStyle(PPServiceViewerPressStyle())
                        .disabled(!pendingIDs.isEmpty)
                        .opacity(pendingIDs.isEmpty ? 1 : 0.45)
                    }
                }
                .frame(maxWidth: 640, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, PPSpace.screenMargin)
                .padding(.bottom, PPSpace.xl)
            }
        }
        .background(Color.ppBackground.ignoresSafeArea())
        .foregroundStyle(Color.ppTextPrimary)
        .font(PPAccessoryTypography.body)
        .tint(Color.ppPrimary)
        .multilineTextAlignment(.leading)
        .interactiveDismissDisabled(!pendingIDs.isEmpty)
        .onAppear {
            guard authHandle == nil else { return }
            authHandle = Auth.auth().addStateDidChangeListener { _,_ in load() }
        }
        .onDisappear {
            if let authHandle { Auth.auth().removeStateDidChangeListener(authHandle) }
            authHandle = nil
            stop()
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: PPSpace.md) {
            Text(PPServiceViewerL10n.text(focused ? "svc_detail" : "svc_mine"))
                .font(PPAccessoryTypography.title)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($titleFocused)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button { dismiss() } label: {
                Text(PPServiceViewerL10n.text("svc_done"))
                    .font(PPAccessoryTypography.bodyBold)
                    .foregroundStyle(Color.ppAccentText)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PPServiceViewerPressStyle())
            .disabled(!pendingIDs.isEmpty)
            .opacity(pendingIDs.isEmpty ? 1 : 0.45)
        }
        .frame(maxWidth: 640)
        .padding(.horizontal, typeSize.isAccessibilitySize ? 0 : PPSpace.screenMargin)
        .padding(.top, PPSpace.base)
        .padding(.bottom, PPSpace.md)
    }
    private func stop() {
        token = UUID()
        if let listener { ServicesManager.sharedInstance().stopServiceRequestsListener(listener) }
        listener = nil
    }
    private func load() {
        stop()
        rows = []
        error = nil
        guard let actor = Auth.auth().currentUser, !actor.isAnonymous,
              expectedActor == actor.uid else {
            loading = false
            error = PPServiceViewerL10n.text("svc_signin")
            return
        }
        loading = true
        let generation = token
        listener = ServicesManager.sharedInstance().listenCustomerHistory(limit, requestID: showAll ? nil : focusID) { raw, issue in
            guard generation == token, actor.uid == Auth.auth().currentUser?.uid else { return }
            loading = false
            error = issue?.localizedDescription
            rows = raw.compactMap { PPServiceRequestItem(dict: $0) }
            if let focusID, let index = rows.firstIndex(where: { $0.id == focusID }) {
                let item = rows.remove(at: index)
                rows.insert(item, at: 0)
            }
        }
    }
}

@available(iOS 15.0, *)
private struct PPServiceRequestTarget: Identifiable {
    let id: String
    let title: String
    let ownerUID: String
    let providerUID: String
    let typeText: String
    let symbol: String
    let photoURL: String?

    init(snapshot: PPServiceViewerSnapshot, ownerUID: String) {
        id = snapshot.serviceID
        title = snapshot.title
        self.ownerUID = ownerUID
        providerUID = snapshot.ownerID
        typeText = snapshot.serviceTypeText
        symbol = snapshot.symbol
        photoURL = snapshot.info.photos.first
    }
}

@available(iOS 15.0, *)
private struct PPServiceRequestComposerSheet: View {
    let target: PPServiceRequestTarget
    let onSubmitted: (String) -> Void
    let onClose: () -> Void

    private struct Quote {
        let id: String
        let title: String
        let business: String
        let price: String
    }

    private enum PriceState {
        case idle, checking
        case ready(Quote)
        case retry(String)
        case stopped(message: String, restricted: Bool)
    }

    private enum PetChoice: Hashable {
        case none, manual, saved(String)
    }

    @State private var priceState: PriceState = .idle
    @State private var pets: [PPPetProfile] = []
    @State private var loadingPets = false
    @State private var petLoadFailed = false
    @State private var petChoice: PetChoice = .none
    @State private var petName = ""
    @State private var wantsTime = false
    @State private var preferred = Date().addingTimeInterval(3600)
    @State private var notes = ""
    @State private var showsNotes = false
    @State private var submitting = false
    @State private var submissionError: String?
    @State private var errorRevision = 0
    @AccessibilityFocusState private var errorFocused: Bool
    @AccessibilityFocusState private var quoteFocused: Bool
    @FocusState private var editing: Field?
    @ScaledMetric(relativeTo: .body) private var notesHeight: CGFloat = 92
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.verticalSizeClass) private var verticalSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private enum Field: Hashable { case name, notes }

    private var quote: Quote? {
        if case .ready(let value) = priceState { return value }
        return nil
    }

    private var stopped: Bool {
        if case .stopped = priceState { return true }
        return false
    }

    private var hasDetails: Bool {
        petChoice != .none || !notes.isEmpty || wantsTime
    }

    private var showsDetails: Bool {
        switch priceState {
        case .ready, .retry: return true
        case .checking: return errorRevision > 0 || hasDetails || showsNotes
        case .stopped: return hasDetails
        case .idle: return false
        }
    }

    private var inlineAction: Bool {
        typeSize >= .xxLarge || verticalSize == .compact || editing != nil
    }

    private var issueText: String? {
        switch priceState {
        case .retry(let message), .stopped(let message, _): return message
        default: return submissionError
        }
    }

    // Start with the service and its availability. A successful check or
    // recoverable failure opens the editor without replacing the sheet.
    var body: some View {
        if #available(iOS 16.0, *) {
            let compact = !showsDetails && !reduceMotion && typeSize <= .large && verticalSize != .compact
            requestContent
                .presentationDetents(compact ? [.height(500), .large] : [.large])
                .presentationDragIndicator(.visible)
        } else {
            requestContent
        }
    }

    private var requestContent: some View {
        NavigationView {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: PPSpace.lg) {
                        serviceSummary
                        if case .stopped(let message, let restricted) = priceState {
                            unavailable(message, restricted: restricted)
                        }
                        if showsDetails {
                            careDetails
                                .disabled(submitting || stopped)
                                .onAppear {
                                    if pets.isEmpty && !petLoadFailed { loadPets() }
                                }
                        }
                        if inlineAction { decisionArea }
                    }
                    .frame(maxWidth: 640, alignment: .leading)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, PPSpace.screenMargin)
                    .padding(.vertical, PPSpace.base)
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if !inlineAction {
                        decisionArea
                            .frame(maxWidth: 640)
                            .padding(.horizontal, PPSpace.screenMargin)
                            .padding(.vertical, PPSpace.md)
                            .frame(maxWidth: .infinity)
                            .background(Color.ppSurface.ignoresSafeArea(edges: .bottom))
                            .overlay(alignment: .top) { Divider() }
                    }
                }
                .serviceViewerOnChange(of: errorRevision) { _ in
                    guard let message = issueText else { return }
                    guard editing == nil else {
                        UIAccessibility.post(notification: .announcement, argument: message)
                        return
                    }
                    if inlineAction || stopped { proxy.scrollTo("request-issue", anchor: .center) }
                    errorFocused = true
                }
                .serviceViewerOnChange(of: quote?.id) { id in
                    guard id != nil, editing == nil, errorRevision > 0, submissionError == nil else { return }
                    if inlineAction { proxy.scrollTo("request-decision", anchor: .bottom) }
                    quoteFocused = true
                }
            }
            .background(Color.ppBackground.ignoresSafeArea())
            .foregroundStyle(Color.ppTextPrimary)
            .font(PPAccessoryTypography.body)
            .multilineTextAlignment(.leading)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(PPServiceViewerL10n.text("service_request_title")).font(PPAccessoryTypography.headline)
                        .accessibilityAddTraits(.isHeader)
                }
                ToolbarItem(placement: .cancellationAction) {
                    if !stopped {
                        Button(action: onClose) {
                            Text(PPServiceViewerL10n.text("Cancel")).font(PPAccessoryTypography.bodyBold)
                        }
                        .disabled(submitting)
                    }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button(PPServiceViewerL10n.text("Done")) { editing = nil }
                        .font(PPAccessoryTypography.bodyBold)
                }
            }
        }
        .navigationViewStyle(.stack)
        .interactiveDismissDisabled(submitting)
        .onAppear {
            if case .idle = priceState { preview() }
        }
    }

    private var serviceSummary: some View {
        let title = quote?.title ?? target.title
        return HStack(spacing: PPSpace.md) {
            if !typeSize.isAccessibilitySize { serviceArtwork }
            VStack(alignment: .leading, spacing: PPSpace.xs) {
                if !target.typeText.isEmpty && target.typeText != title {
                    Text(target.typeText)
                        .font(PPAccessoryTypography.calloutBold)
                        .foregroundStyle(Color.ppAccentText)
                }
                Text(title).font(PPAccessoryTypography.title).accessibilityAddTraits(.isHeader)
                if let quote {
                    Text(quote.business.isEmpty ? PPServiceViewerL10n.text("svc_provider") : quote.business)
                        .font(PPAccessoryTypography.subheadline)
                        .foregroundStyle(Color.ppTextSecondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(PPSpace.base)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var serviceArtwork: some View {
        let side: CGFloat = 64
        let fallback = ZStack {
            Color.ppSoftRose
            Image(systemName: target.symbol)
                .font(.title2.weight(.medium))
                .foregroundStyle(Color.ppAccentText)
        }
        return Group {
            if let photo = target.photoURL {
                AppRemoteImage(urlString: photo, displaySize: CGSize(width: side, height: side),
                               contentMode: .fill, showsRetryAction: false) {
                    fallback
                } failurePlaceholder: {
                    fallback
                }
            } else {
                fallback
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
        .accessibilityHidden(true)
    }

    private func unavailable(_ message: String, restricted: Bool) -> some View {
        VStack(spacing: PPSpace.md) {
            Image(systemName: restricted ? "lock.fill" : "calendar.badge.minus")
                .font(.title2.weight(.medium))
                .foregroundStyle(Color.ppAccentText)
                .frame(width: 52, height: 52)
                .background(Color.ppSoftRose, in: Circle())
                .accessibilityHidden(true)
            Text(PPServiceViewerL10n.text(restricted ? "svc_request_restricted" : "svc_booking_closed"))
                .font(PPAccessoryTypography.title)
            Text(message)
                .font(PPAccessoryTypography.body)
                .foregroundStyle(Color.ppTextSecondary)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, PPSpace.md)
        .padding(.vertical, PPSpace.xl)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityFocused($errorFocused)
        .accessibilityIdentifier("service.request.unavailable")
        .id("request-issue")
    }

    private var decisionArea: some View {
        VStack(alignment: .leading, spacing: PPSpace.md) {
            switch priceState {
            case .idle, .checking:
                HStack(spacing: PPSpace.md) {
                    ProgressView().tint(Color.ppPrimary).accessibilityHidden(true)
                    Text(PPServiceViewerL10n.text("svc_checking"))
                        .font(PPAccessoryTypography.bodyBold)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, minHeight: 52)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("service.request.checking")
            case .stopped:
                Button(action: onClose) {
                    actionLabel("svc_return_to_service", symbol: "arrow.backward")
                }
                .buttonStyle(PPServiceViewerPressStyle())
                .accessibilityIdentifier("service.request.return")
            case .retry(let message):
                issue(message)
                Button { preview() } label: {
                    actionLabel("svc_retry_quote", symbol: "arrow.clockwise")
                }
                .buttonStyle(PPServiceViewerPressStyle())
                .accessibilityHint(PPServiceViewerL10n.text("svc_retry_quote_hint"))
                .accessibilityIdentifier("service.request.retryPrice")
            case .ready(let quote):
                quoteSummary(quote)
                if let submissionError { issue(submissionError) }
                Button(action: submit) {
                    actionLabel(submitting ? "service_request_sending" : "service_request_submit", symbol: "paperplane.fill")
                }
                .buttonStyle(PPServiceViewerPressStyle())
                .disabled(submitting || missingPet)
                .accessibilityIdentifier("service.request.send")
            }
        }
        .id("request-decision")
    }

    private func quoteSummary(_ quote: Quote) -> some View {
        let label = Text(PPServiceViewerL10n.text("svc_price"))
            .font(PPAccessoryTypography.bodyBold)
        let amount = Text(quote.price)
            .font(PPAccessoryTypography.title)
            .foregroundStyle(Color.ppAccentText)
        let stackedPrice = VStack(alignment: .leading, spacing: PPSpace.xs) {
            label
            amount
        }
        return VStack(alignment: .leading, spacing: PPSpace.xs) {
            if #available(iOS 16.0, *), typeSize < .xxLarge {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: PPSpace.sm) {
                        label
                        Spacer(minLength: 0)
                        amount
                    }
                    stackedPrice
                }
            } else {
                stackedPrice
            }
            Text(PPServiceViewerL10n.text("svc_ask"))
                .font(PPAccessoryTypography.callout)
                .foregroundStyle(Color.ppTextSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityFocused($quoteFocused)
        .accessibilityIdentifier("service.request.quote")
    }

    private func issue(_ message: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: PPSpace.sm) {
            Image(systemName: "info.circle")
                .foregroundStyle(Color.ppAccentText)
                .accessibilityHidden(true)
            Text(message).font(PPAccessoryTypography.body).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityFocused($errorFocused)
        .id("request-issue")
    }

    private var careDetails: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            HStack(alignment: .firstTextBaseline, spacing: PPSpace.sm) {
                Text(PPServiceViewerL10n.text("svc_detail")).font(PPAccessoryTypography.bodyBold)
                Spacer(minLength: 0)
                Text(PPServiceViewerL10n.text("svc_details_optional"))
                    .font(PPAccessoryTypography.callout)
                    .foregroundStyle(Color.ppTextSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, PPSpace.xs)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: PPSpace.sm) {
                petSection
                Divider()
                timeSection
                Divider()
                instructionsSection
            }
            .tint(Color.ppPrimary)
            .padding(.horizontal, PPSpace.base)
            .padding(.vertical, PPSpace.sm)
            .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous))
        }
    }

    private func fieldTitle(_ key: String, symbol: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: PPSpace.sm) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.ppAccentText)
                .accessibilityHidden(true)
            Text(PPServiceViewerL10n.text(key))
                .font(PPAccessoryTypography.headline)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func choiceRow(_ key: String, symbol: String, value: String, indicator: String) -> some View {
        let label = fieldTitle(key, symbol: symbol).foregroundStyle(Color.ppTextPrimary)
        let choice = HStack(spacing: PPSpace.sm) {
            Text(value).font(PPAccessoryTypography.bodyBold)
            Image(systemName: indicator).font(.subheadline.weight(.medium)).accessibilityHidden(true)
        }
        .foregroundStyle(Color.ppAccentText)
        return Group {
            if #available(iOS 16.0, *), typeSize < .xxLarge {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: PPSpace.sm) {
                        label
                        Spacer(minLength: 0)
                        choice
                    }
                    VStack(alignment: .leading, spacing: PPSpace.xs) {
                        label
                        choice
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: PPSpace.xs) {
                    label
                    choice
                }
            }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var selectedPet: String {
        if case .saved(let id) = petChoice { return id }
        return ""
    }

    private var missingPet: Bool {
        !selectedPet.isEmpty && !pets.contains { $0.petID == selectedPet }
    }

    private var petLabel: String {
        switch petChoice {
        case .none: return PPServiceViewerL10n.text(loadingPets ? "Loading" : "svc_select_pet")
        case .manual: return PPServiceViewerL10n.text("svc_manual")
        case .saved(let id):
            return pets.first { $0.petID == id }?.name ?? PPServiceViewerL10n.text("svc_pet_missing")
        }
    }

    private var petSection: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            Menu {
                Picker(PPServiceViewerL10n.text("svc_choose_pet"), selection: $petChoice) {
                    Text(PPServiceViewerL10n.text("svc_no_pet")).tag(PetChoice.none)
                    if missingPet {
                        Text(PPServiceViewerL10n.text("svc_pet_missing")).tag(petChoice).disabled(true)
                    }
                    ForEach(pets, id: \.petID) { pet in
                        Text(pet.name).tag(PetChoice.saved(pet.petID))
                    }
                    Text(PPServiceViewerL10n.text("svc_manual")).tag(PetChoice.manual)
                }
                .pickerStyle(.inline)
                if petLoadFailed {
                    Button(PPServiceViewerL10n.text("svc_reload_pets"), action: loadPets)
                }
            } label: {
                choiceRow("svc_pet", symbol: "pawprint.fill", value: petLabel, indicator: "chevron.up.chevron.down")
            }
            .accessibilityLabel(PPServiceViewerL10n.text("svc_choose_pet"))
            .accessibilityValue(petChoice == .none ? PPServiceViewerL10n.text("svc_no_pet") : petLabel)
            .accessibilityIdentifier("service.request.petChoice")
            .serviceViewerOnChange(of: petChoice) { choice in
                editing = choice == .manual ? .name : nil
                submissionError = nil
            }
            if missingPet {
                Text(PPServiceViewerL10n.text("svc_pet_unavailable"))
                    .font(PPAccessoryTypography.subheadline)
                    .foregroundStyle(Color.ppTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if petChoice == .manual {
                TextField(PPServiceViewerL10n.text("service_request_pet"), text: $petName,
                          prompt: Text(PPServiceViewerL10n.text("svc_pet_name_prompt"))
                            .foregroundColor(Color.ppTextSecondary))
                    .focused($editing, equals: .name)
                    .submitLabel(.next)
                    .onSubmit {
                        showsNotes = true
                        editing = .notes
                    }
                    .padding(.horizontal, PPSpace.md)
                    .padding(.vertical, PPSpace.sm)
                    .frame(minHeight: 48)
                    .background(fieldBackground(.name))
                    .accessibilityLabel(PPServiceViewerL10n.text("service_request_pet"))
                    .accessibilityIdentifier("service.request.petName")
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: petChoice)
    }

    private var timeSection: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            Toggle(isOn: $wantsTime) {
                fieldTitle("svc_time", symbol: "calendar")
            }
            .frame(minHeight: 44)
            .accessibilityHint(PPServiceViewerL10n.text("svc_ask"))
            if wantsTime {
                DatePicker(PPServiceViewerL10n.text("svc_time"), selection: $preferred, in: Date()...)
                    .datePickerStyle(.compact).labelsHidden()
                    .frame(minHeight: 44)
                    .accessibilityLabel(PPServiceViewerL10n.text("svc_time"))
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: wantsTime)
        .serviceViewerOnChange(of: wantsTime) { _ in submissionError = nil }
        .serviceViewerOnChange(of: preferred) { _ in submissionError = nil }
    }

    private func fieldBackground(_ field: Field) -> some View {
        let shape = RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous)
        return shape.fill(Color.ppBackground)
            .overlay(shape.strokeBorder(editing == field ? Color.ppAccentText : Color.ppBorder,
                                        lineWidth: editing == field ? 2 : 1))
    }

    @ViewBuilder private var notesEditor: some View {
        let editor = TextEditor(text: $notes)
        if #available(iOS 16.0, *) {
            editor.scrollContentBackground(.hidden)
        } else {
            editor
        }
    }

    private var instructionsSection: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            Button {
                if showsNotes {
                    editing = nil
                }
                showsNotes.toggle()
            } label: {
                choiceRow("svc_notes", symbol: "note.text",
                          value: PPServiceViewerL10n.text(showsNotes ? "Done" : (notes.isEmpty ? "Add" : "svc_edit_notes")),
                          indicator: showsNotes ? "chevron.up" : "chevron.down")
            }
            .buttonStyle(PPServiceViewerPressStyle())
            .accessibilityIdentifier("service.request.toggleNotes")
            if showsNotes {
                noteField
                    .onAppear { if !stopped && !submitting { editing = .notes } }
            } else if !notes.isEmpty {
                Text(notes)
                    .lineLimit(stopped ? nil : 2)
                    .font(PPAccessoryTypography.body)
                    .foregroundStyle(Color.ppTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: showsNotes)
    }

    private var noteField: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            ZStack(alignment: .topLeading) {
                notesEditor
                    .font(PPAccessoryTypography.body)
                    .frame(minHeight: notesHeight)
                    .focused($editing, equals: .notes)
                    .accessibilityLabel(PPServiceViewerL10n.text("svc_notes"))
                    .accessibilityHint(PPServiceViewerL10n.text("svc_notes_prompt"))
                    .accessibilityIdentifier("service.request.notes")
                if notes.isEmpty {
                    Text(PPServiceViewerL10n.text("svc_notes_prompt"))
                        .font(PPAccessoryTypography.body)
                        .foregroundStyle(Color.ppTextSecondary)
                        .padding(.horizontal, PPSpace.xs)
                        .padding(.vertical, PPSpace.sm)
                        .fixedSize(horizontal: false, vertical: true)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .padding(PPSpace.sm)
            .background(fieldBackground(.notes))
            if editing == .notes || !notes.isEmpty {
                Text(PPServiceViewerL10n.format("svc_notes_count",
                    PPServiceViewerL10n.number(Double(notes.utf16.count)), PPServiceViewerL10n.number(1000)))
                    .font(PPAccessoryTypography.callout)
                    .foregroundStyle(notes.utf16.count > 1000 ? Color.ppAccentText : Color.ppTextSecondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }

    private func actionLabel(_ key: String, symbol: String) -> some View {
        HStack(spacing: PPSpace.sm) {
            if submitting {
                ProgressView().tint(.white).accessibilityHidden(true)
            } else if !typeSize.isAccessibilitySize {
                Image(systemName: symbol).accessibilityHidden(true)
            }
            Text(PPServiceViewerL10n.text(key))
                .font(PPAccessoryTypography.bodyBold)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, PPSpace.md)
        .padding(.vertical, PPSpace.sm)
        .frame(maxWidth: .infinity, minHeight: 52)
        .foregroundStyle(Color.white)
        .background(Color.ppPrimary, in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
        .contentShape(Rectangle())
    }

    private func loadPets() {
        guard !loadingPets, !stopped,
              ServicesManager.sharedInstance().currentAuthenticatedUserID() == target.ownerUID else { return }
        loadingPets = true
        petLoadFailed = false
        UserManager.shared().fetchPetProfilesForCurrentUser { profiles, error in
            DispatchQueue.main.async {
                loadingPets = false
                guard ServicesManager.sharedInstance().currentAuthenticatedUserID() == target.ownerUID else { return }
                petLoadFailed = error != nil
                guard error == nil else { return }
                pets = (profiles ?? []).filter {
                    !$0.petID.isEmpty && !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                }
            }
        }
    }

    private func preview() {
        switch priceState {
        case .idle, .retry: break
        case .checking, .ready, .stopped: return
        }
        guard !submitting else { return }
        let manager = ServicesManager.sharedInstance()
        guard manager.currentAuthenticatedUserID() == target.ownerUID else {
            stopBooking(PPServiceViewerL10n.text("service_request_account_changed"), restricted: true)
            return
        }
        editing = nil
        priceState = .checking
        errorFocused = false
        quoteFocused = false
        manager.previewCareRequest(target.id, provider: target.providerUID) { data, error in
            guard manager.currentAuthenticatedUserID() == target.ownerUID else {
                stopBooking(PPServiceViewerL10n.text("service_request_account_changed"), restricted: true)
                return
            }
            if let error {
                let issue = error as NSError
                if issue.domain == "ServicesManager" {
                    switch issue.code {
                    case FunctionsErrorCode.permissionDenied.rawValue:
                        stopBooking(PPServiceViewerL10n.text("svc_booking_denied"), restricted: true)
                        return
                    case FunctionsErrorCode.failedPrecondition.rawValue, FunctionsErrorCode.notFound.rawValue,
                         FunctionsErrorCode.aborted.rawValue, FunctionsErrorCode.invalidArgument.rawValue:
                        stopBooking(error.localizedDescription)
                        return
                    default: break
                    }
                }
                requirePriceCheck(error.localizedDescription)
                return
            }
            guard let data, let id = data["quoteID"] as? String, !id.isEmpty,
                  let price = data["quotedPrice"] as? NSNumber, CFGetTypeID(price) != CFBooleanGetTypeID(),
                  price.doubleValue.isFinite, price.doubleValue >= 0,
                  let currency = data["currency"] as? String, !currency.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                requirePriceCheck(PPServiceViewerL10n.text("svc_quote_unavailable"))
                return
            }
            let title = (data["serviceTitle"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let amount = price.doubleValue > 0
                ? price.doubleValue.formatted(.currency(code: currency).locale(PPServiceViewerL10n.locale))
                : PPServiceViewerL10n.text("svc_unknown")
            priceState = .ready(Quote(id: id, title: title.isEmpty ? target.title : title,
                                      business: data["providerName"] as? String ?? "", price: amount))
            if submissionError != nil { errorRevision += 1 }
        }
    }

    private func stopBooking(_ message: String, restricted: Bool = false) {
        editing = nil
        errorFocused = false
        showsNotes = false
        priceState = .stopped(message: message, restricted: restricted)
        errorRevision += 1
    }

    private func requirePriceCheck(_ message: String) {
        errorFocused = false
        priceState = .retry(message)
        errorRevision += 1
    }

    private func showError(_ message: String) {
        errorFocused = false
        submissionError = message
        errorRevision += 1
    }

    private func submit() {
        guard !submitting, let quote else { return }
        editing = nil
        errorFocused = false
        let manager = ServicesManager.sharedInstance()
        guard manager.currentAuthenticatedUserID() == target.ownerUID else {
            stopBooking(PPServiceViewerL10n.text("service_request_account_changed"), restricted: true)
            return
        }
        let pet: String
        switch petChoice {
        case .none: pet = ""
        case .manual: pet = petName.trimmingCharacters(in: .whitespacesAndNewlines)
        case .saved(let id):
            guard let profile = pets.first(where: { $0.petID == id }) else {
                showError(PPServiceViewerL10n.text("svc_pet_unavailable"))
                return
            }
            pet = profile.name
        }
        let quoteID = quote.id
        let time = wantsTime ? NSNumber(value: Int64(preferred.timeIntervalSince1970 / 60) * 60_000) : nil
        let message = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        guard pet.utf16.count <= 120, message.utf16.count <= 1000 else {
            showError(PPServiceViewerL10n.text("service_request_input_length"))
            return
        }

        // Remember only a draft fingerprint and its random receipt key. Never
        // persist care instructions or pet names in the retry registry.
        let intent = [target.ownerUID, target.id, target.providerUID, quoteID, selectedPet, pet, message, time?.stringValue ?? ""]
        guard let bytes = try? JSONEncoder().encode(intent) else {
            showError(PPServiceViewerL10n.text("service_request_failed"))
            return
        }
        let key = "pp.pendingCare." + Data(SHA256.hash(data: bytes)).base64EncodedString()
        let pendingID = UserDefaults.standard.string(forKey: key)
        // A delayed replay may already have a server receipt. Only reject
        // a past time locally for a new command.
        if pendingID == nil, let time, time.doubleValue <= Date().timeIntervalSince1970 * 1000 {
            showError(PPServiceViewerL10n.text("svc_future"))
            return
        }
        let attempt = Submission(commandID: pendingID ?? UUID().uuidString, petID: selectedPet,
                                 preferred: time, petName: pet, notes: message)
        submitting = true
        submissionError = nil
        UserDefaults.standard.set(attempt.commandID, forKey: key)
        manager.submitCareRequest(target.id, provider: target.providerUID, petID: attempt.petID,
                                  name: attempt.petName, notes: attempt.notes, preferredMs: attempt.preferred,
                                  quoteID: quoteID, commandID: attempt.commandID) { requestID, error in
            submitting = false
            guard manager.currentAuthenticatedUserID() == target.ownerUID else {
                stopBooking(PPServiceViewerL10n.text("service_request_account_changed"), restricted: true)
                return
            }
            func clearAttempt() {
                if UserDefaults.standard.string(forKey: key) == attempt.commandID {
                    UserDefaults.standard.removeObject(forKey: key)
                }
            }
            if let error {
                let issue = error as NSError
                guard issue.domain == "ServicesManager" else {
                    showError(error.localizedDescription)
                    return
                }
                switch issue.code {
                case FunctionsErrorCode.permissionDenied.rawValue:
                    stopBooking(PPServiceViewerL10n.text("svc_booking_denied"), restricted: true)
                case FunctionsErrorCode.aborted.rawValue:
                    clearAttempt()
                    requirePriceCheck(PPServiceViewerL10n.text("svc_quote_changed"))
                case FunctionsErrorCode.notFound.rawValue:
                    clearAttempt()
                    stopBooking(PPServiceViewerL10n.text("svc_offer_unavailable"))
                case FunctionsErrorCode.failedPrecondition.rawValue:
                    clearAttempt()
                    if attempt.petID.isEmpty {
                        stopBooking(PPServiceViewerL10n.text("svc_offer_unavailable"))
                    } else {
                        // Creation checks the pet after the offer. Recheck the
                        // offer separately before asking to change the pet.
                        submissionError = PPServiceViewerL10n.text("svc_pet_unavailable")
                        requirePriceCheck(PPServiceViewerL10n.text("svc_quote_changed"))
                        loadPets()
                        preview()
                    }
                case FunctionsErrorCode.invalidArgument.rawValue:
                    clearAttempt()
                    showError(attempt.preferred == nil ? error.localizedDescription : PPServiceViewerL10n.text("svc_future"))
                default:
                    // Keep the command ID on an ambiguous transport failure.
                    showError(error.localizedDescription)
                }
            } else if let requestID, !requestID.isEmpty {
                clearAttempt()
                onSubmitted(requestID)
            } else {
                showError(PPServiceViewerL10n.text("service_request_failed"))
            }
        }
    }
}
