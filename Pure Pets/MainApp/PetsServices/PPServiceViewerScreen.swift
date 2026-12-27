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
                                 onOpen: { openRequest(activeReceipt) },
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

    private func openRequest(_ id: String) {
        guard let presenter = store.presentingViewController, let uid = store.actorID else { return }
        PPServiceRequestHistoryRouter.present(from: presenter, requestID: id, actorUID: uid)
    }

    private func serviceRequestsSection(_ items: [PPServiceRequestItem], isProvider: Bool, hasReceipt: Bool) -> some View {
        VStack(alignment: .leading, spacing: PPSpace.md) {
            Text(PPServiceViewerL10n.text(hasReceipt ? "svc_other_requests" : "svc_requests"))
                .font(PPAccessoryTypography.headline)
                .foregroundStyle(Color.ppTextPrimary)
                .accessibilityAddTraits(.isHeader)
            ForEach(items) { req in
                PPServiceRequestRow(request: req, provider: isProvider,
                                    onOpen: isProvider ? nil : { openRequest(req.id) })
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
    let serviceID: String
    let providerUID: String
    let customerUID: String
    let serverConfirmed: Bool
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
    let location: String
    let notes: String

    init?(dict: [String: Any]) {
        guard let id = dict["requestId"] as? String, !id.isEmpty else { return nil }
        self.id = id
        serviceID = dict["serviceId"] as? String ?? ""
        providerUID = dict["providerUid"] as? String ?? ""
        customerUID = dict["customerUid"] as? String ?? ""
        serverConfirmed = dict["serverConfirmed"] as? Bool == true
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
        self.location = dict["locationText"] as? String ?? ""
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

// Only the authenticated customer's server-confirmed request can invite a review.
// The same binding is checked again against current documents in the review transaction.
struct PPServiceCompletion: Identifiable, Equatable {
    let id: String
    let serviceID: String
    let providerUID: String
    let customerUID: String
    let title: String
    let provider: String
    let pet: String

    init?(_ request: PPServiceRequestItem, actorUID: String?) {
        guard request.status == "completed", request.serverConfirmed,
              request.customerUID == actorUID, request.customerUID != request.providerUID,
              [request.id, request.serviceID, request.providerUID, request.customerUID].allSatisfy({
                  !$0.isEmpty && !$0.contains("/") && $0 != "." && $0 != ".." &&
                  $0 == $0.trimmingCharacters(in: .whitespacesAndNewlines)
              }) else { return nil }
        id = request.id
        serviceID = request.serviceID
        providerUID = request.providerUID
        customerUID = request.customerUID
        title = request.title
        provider = request.business
        pet = request.petName
    }

    func matches(_ data: [String: Any]?) -> Bool {
        data?["requestId"] as? String == id && data?["serviceId"] as? String == serviceID &&
        data?["customerUid"] as? String == customerUID && data?["providerUid"] as? String == providerUID &&
        data?["status"] as? String == "completed"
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

    func requestLink(primary: Bool = false, secondaryInk: Color = .ppAccentText) -> some View {
        font(PPAccessoryTypography.bodyBold)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, PPSpace.md)
            .padding(.vertical, PPSpace.sm)
            .frame(maxWidth: .infinity, minHeight: 48)
            .foregroundStyle(primary ? Color.white : secondaryInk)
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
    let onOpen: () -> Void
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
            PPCustomerRequestsEntry(action: onOpen)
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
        VStack(alignment: .leading, spacing: detail ? 0 : PPSpace.md) {
            if detail {
                if let date = request.preferred {
                    fact("svc_time", PPServiceViewerL10n.startDate(date))
                    Divider()
                }
                fact("svc_price", request.price.isEmpty ? PPServiceViewerL10n.text("svc_unknown") : request.price)
                if !request.petName.isEmpty {
                    Divider()
                    fact("svc_pet", request.petName)
                }
                if !request.location.isEmpty {
                    Divider()
                    fact("svc_location", request.location)
                }
            } else {
                heading
                let party = provider ? request.customer : request.business
                if !party.isEmpty {
                    Label(party, systemImage: provider ? "person" : "building.2")
                        .font(PPAccessoryTypography.body)
                        .foregroundStyle(Color.ppTextSecondary)
                        .accessibilityLabel(PPServiceViewerL10n.text(provider ? "svc_customer" : "svc_provider") + " " + party)
                }
                Divider()
                if !request.petName.isEmpty { fact("svc_pet", request.petName) }
                if let date = request.preferred { fact("svc_time", PPServiceViewerL10n.startDate(date)) }
            }
            if !request.notes.isEmpty {
                VStack(alignment: .leading, spacing: PPSpace.xs) {
                    Text(PPServiceViewerL10n.text("svc_notes"))
                        .font(PPAccessoryTypography.calloutBold).foregroundStyle(Color.ppTextSecondary)
                    Text(request.notes).font(PPAccessoryTypography.body)
                }
                .accessibilityElement(children: .combine)
                .padding(.top, detail ? PPSpace.md : 0)
            }
            if !detail && !request.outcome.isEmpty {
                Label(request.outcome, systemImage: "info.circle")
                    .font(PPAccessoryTypography.body)
                    .foregroundStyle(Color.ppTextPrimary)
            }
            if !detail {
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
        if request.price.isEmpty {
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
        .padding(.vertical, detail ? PPSpace.md : 0)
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
    var onOpen: (() -> Void)? = nil
    var onBusy: (Bool) -> Void = { _ in }
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: PPSpace.md) {
            PPRequestStatus(status: request.status)
            PPRequestFacts(request: request, provider: provider, detail: false)
            if let onOpen {
                PPCustomerRequestsEntry(action: onOpen).disabled(busy)
            }
            PPRequestActions(request: request, provider: provider, onBusy: { value in
                busy = value
                onBusy(value)
            })
        }
        .requestSurface()
    }
}

@available(iOS 15.0, *)
private struct PPRequestActions: View {
    let request: PPServiceRequestItem
    let provider: Bool
    let onBusy: (Bool) -> Void
    enum Presentation { case row, summary, help }
    var presentation: Presentation = .row
    @Environment(\.colorScheme) private var scheme

    private var errorInk: Color {
        presentation == .help && scheme == .light ? .ppPressedAction : .ppError
    }

    private var secondaryInk: Color {
        presentation == .help ? .ppTextPrimary : .ppAccentText
    }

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
            if presentation != .summary { controls }
        }
        .serviceViewerOnChange(of: request.revision) { current in
            guard !action.isEmpty && current != revision else { return }
            if busy { revisionAdvanced = true } else { stale() }
        }
    }

    @ViewBuilder private var controls: some View {
        if let failure {
            Label(failure, systemImage: "exclamationmark.circle")
                .foregroundStyle(errorInk)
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
                            .foregroundStyle(errorInk)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(Rectangle())
                    } else {
                        Text(PPServiceViewerL10n.text("svc_" + op))
                            .requestLink(primary: op != "dispute", secondaryInk: secondaryInk)
                    }
                }
                .buttonStyle(PPServiceViewerPressStyle())
            }
        } else {
            confirmation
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
                        .font(PPAccessoryTypography.callout).foregroundStyle(errorInk)
                }
            }
            Button { action = ""; reason = ""; failure = nil } label: {
                Text(PPServiceViewerL10n.text("svc_back")).requestLink(secondaryInk: secondaryInk)
            }
            .buttonStyle(PPServiceViewerPressStyle())
            Button(role: isDestructive(action) ? .destructive : nil, action: confirm) {
                Text(PPServiceViewerL10n.text("svc_confirm") + " · " + PPServiceViewerL10n.text("svc_" + action))
                    .font(PPAccessoryTypography.bodyBold)
                    .foregroundStyle(isDestructive(action) ? errorInk : Color.ppAccentText)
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
private struct PPCustomerRequestsEntry: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                Text(PPServiceViewerL10n.text("svc_detail"))
                    .font(PPAccessoryTypography.bodyBold)
                Spacer(minLength: PPSpace.sm)
                Image(systemName: "chevron.forward").accessibilityHidden(true)
            }
            .foregroundStyle(Color.ppAccentText)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(PPServiceViewerPressStyle())
    }
}

@available(iOS 15.0, *)
@objc(PPServiceRequestHistoryRouter)
@MainActor public final class PPServiceRequestHistoryRouter: NSObject {
    @objc(presentFrom:requestID:actorUID:)
    public static func present(from presenter: UIViewController, requestID: String?, actorUID: String) {
        guard let user = Auth.auth().currentUser, !user.isAnonymous, user.uid == actorUID,
              presenter.presentedViewController == nil, !presenter.isBeingDismissed else { return }
        if let requestID, requestID.isEmpty || requestID.contains("/") { return }
        let source = (presenter as? UITabBarController)?.selectedViewController ?? presenter
        guard let navigation = (source as? UINavigationController) ?? source.navigationController else {
            // A standalone notification presenter may not have a navigation stack.
            let controller = PPCustomerRequestController(requestID: requestID, actorUID: actorUID)
            let navigation = UINavigationController(rootViewController: controller)
            navigation.modalPresentationStyle = .fullScreen
            presenter.present(navigation, animated: !UIAccessibility.isReduceMotionEnabled)
            return
        }
        // A tap can arrive while the app is restoring its navigation stack.
        if let transition = navigation.transitionCoordinator {
            let queued = transition.animate(alongsideTransition: nil) { [weak navigation] _ in
                DispatchQueue.main.async {
                    guard let navigation, navigation.viewIfLoaded?.window != nil else { return }
                    push(on: navigation, requestID: requestID, actorUID: actorUID)
                }
            }
            if queued { return }
        }
        push(on: navigation, requestID: requestID, actorUID: actorUID)
    }

    private static func push(on navigation: UINavigationController, requestID: String?, actorUID: String) {
        guard let user = Auth.auth().currentUser, !user.isAnonymous, user.uid == actorUID,
              !navigation.isBeingDismissed, navigation.presentedViewController == nil else { return }
        let animated = !UIAccessibility.isReduceMotionEnabled
        if let top = navigation.topViewController as? PPCustomerRequestController, top.actorUID == actorUID {
            guard !top.busy, top.requestID != requestID else { return }
            if let previous = navigation.viewControllers.dropLast().last as? PPCustomerRequestController,
               previous.actorUID == actorUID, previous.requestID == requestID {
                navigation.popViewController(animated: animated)
                return
            }
        }
        let controller = PPCustomerRequestController(requestID: requestID, actorUID: actorUID)
        navigation.pushViewController(controller, animated: animated)
    }
}

@available(iOS 15.0, *)
@MainActor private final class PPCustomerRequestController: UIViewController {
    let requestID: String?
    let actorUID: String
    private var priorBarHidden: Bool?
    private var priorPopEnabled: Bool?
    private(set) var busy = false

    init(requestID: String?, actorUID: String) {
        self.requestID = requestID
        self.actorUID = actorUID
        super.init(nibName: nil, bundle: nil)
        hidesBottomBarWhenPushed = true
    }

    required init?(coder: NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage()
        let content = PPCustomerRequestHistory(focusID: requestID, expectedActor: actorUID,
            onBack: { [weak self] in self?.goBack() },
            onOpen: { [weak self] id in
                guard let self, !self.busy else { return }
                PPServiceRequestHistoryRouter.present(from: self, requestID: id, actorUID: self.actorUID)
            },
            onBusy: { [weak self] pending in
                self?.busy = pending
                self?.updatePopGesture()
            })
            .environment(\.layoutDirection, Language.isRTL() ? .rightToLeft : .leftToRight)
            .environment(\.locale, PPServiceViewerL10n.locale)
        let host = UIHostingController(rootView: content)
        addChild(host)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
        host.didMove(toParent: self)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        guard let navigationController else { return }
        priorBarHidden = navigationController.isNavigationBarHidden
        priorPopEnabled = navigationController.interactivePopGestureRecognizer?.isEnabled
        navigationController.setNavigationBarHidden(true, animated: animated)
        updatePopGesture()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if let priorBarHidden { navigationController?.setNavigationBarHidden(priorBarHidden, animated: animated) }
        if let priorPopEnabled { navigationController?.interactivePopGestureRecognizer?.isEnabled = priorPopEnabled }
        priorBarHidden = nil
        priorPopEnabled = nil
    }

    private func updatePopGesture() {
        guard let navigationController, navigationController.topViewController === self else { return }
        navigationController.interactivePopGestureRecognizer?.isEnabled = !busy && navigationController.viewControllers.count > 1
    }

    private func goBack() {
        guard !busy, let navigationController, navigationController.topViewController === self,
              navigationController.transitionCoordinator == nil else { return }
        if navigationController.viewControllers.first === self {
            navigationController.dismiss(animated: !UIAccessibility.isReduceMotionEnabled)
        } else {
            navigationController.popViewController(animated: !UIAccessibility.isReduceMotionEnabled)
        }
    }
}

// Retained by the history presenter so a listener refresh or a return from
// My Requests cannot restart the entrance for this visit.
private enum PPRequestEntrance: Equatable {
    case waiting, revealing, settled
}

@available(iOS 15.0, *)
private extension View {
    func requestEntrance(_ phase: PPRequestEntrance, rise: CGFloat, delay: Double = 0,
                         response: Double = 0.42, damping: Double = 0.90, scale: CGFloat = 1) -> some View {
        let visible = phase != .waiting
        let spring = Animation.spring(response: response, dampingFraction: damping).delay(delay)
        return opacity(visible ? 1 : 0)
            .scaleEffect(visible ? 1 : scale, anchor: .bottom)
            .offset(y: visible ? 0 : rise)
            .animation(phase == .revealing ? spring : nil, value: phase)
    }

    @ViewBuilder func requestScrollBegan(_ action: @escaping () -> Void) -> some View {
        if #available(iOS 18.0, *) {
            onScrollPhaseChange { _, phase in
                if phase != .idle { action() }
            }
        } else {
            simultaneousGesture(DragGesture(minimumDistance: 6).onChanged { _ in action() })
        }
    }
}

// On iOS 15/16 keep the offset local to the illustration and its text.
// Measure the unshifted layout frame so the correction never feeds back into it.
@available(iOS 15.0, *)
private struct PPRequestLegacyPin: ViewModifier {
    let space: String
    @State private var top: CGFloat = 0

    func body(content: Content) -> some View {
        content.offset(y: -top)
            .background {
                GeometryReader { geometry in
                    let position = geometry.frame(in: .named(space)).minY
                    Color.clear
                        .onAppear { top = position }
                        .serviceViewerOnChange(of: position) { top = $0 }
                }
            }
    }
}

// The focused request is a presentation of the existing history listener.
// The receipt, provider rows and the paged customer history keep their own layouts.
@available(iOS 15.0, *)
private struct PPServiceRequestDetail<Header: View>: View {
    let request: PPServiceRequestItem
    let header: Header
    @Binding var entrance: PPRequestEntrance
    let pending: Bool
    let onBusy: (Bool) -> Void
    let completion: PPServiceCompletion?
    let onReview: (PPServiceCompletion) -> Void

    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControlEnabled
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var showsHelp = false
    @State private var sheetRaised = false
    @State private var identityHeight: CGFloat = 0

    private enum SheetAnchor: Hashable { case overview, details }
    private enum SheetLayout {
        static var overlap: CGFloat { 27 }
        static var radius: CGFloat { PPSpace.xxl }
        static var scrollClearance: CGFloat { 128 }
        static var scrollSpace: String { "service.request.scroll" }
    }

    private typealias L10n = PPServiceViewerL10n

    private enum Stage: Int, CaseIterable {
        case sent, accepted, started, done

        var titleKey: String {
            switch self {
            case .sent: return "order_history_sent"
            case .accepted: return "order_history_accepted"
            case .started: return "order_history_started"
            case .done: return "order_history_done"
            }
        }
    }

    // Same illustrated backdrop as the product order overview, scoped to this scene.
    private var sky: Color {
        scheme == .dark
            ? Color(red: 41 / 255, green: 34 / 255, blue: 42 / 255)
            : Color(red: 1, green: 243 / 255, blue: 231 / 255)
    }

    private var step: Int? { request.status == "completed" ? Stage.done.rawValue : request.trackingStep }
    private var compactOverview: Bool { typeSize.isAccessibilitySize || verticalSizeClass == .compact }
    private var suppressMotion: Bool { reduceMotion || voiceOverEnabled || switchControlEnabled || scenePhase != .active }
    private var arrival: PPRequestEntrance { suppressMotion ? .settled : entrance }
    private var hasActions: Bool { pending || !request.actions(provider: false).isEmpty }
    private var helpSelected: Bool { showsHelp && hasActions }
    private var statusColor: Color {
        switch request.status {
        case "requested": return .ppAccentText
        case "accepted", "completed": return .ppSuccess
        case "in_progress": return .ppInfo
        case "disputed": return .ppWarning
        default: return .ppTextSecondary
        }
    }

    private func condensed(_ height: CGFloat) -> Bool {
        compactOverview || height < 420 || (height < 560 && typeSize >= .xxLarge)
    }

    private func showsIdentityInOverview(_ height: CGFloat) -> Bool {
        !condensed(height) && identityHeight <= height * 0.16
    }

    var body: some View {
        VStack(spacing: 0) {
            header
                .frame(maxWidth: .infinity)
                .background {
                    (sheetRaised ? Color.ppForeground : sky)
                        .ignoresSafeArea(edges: .top)
                        .animation(suppressMotion ? nil : .easeOut(duration: 0.16), value: sheetRaised)
                }
                .overlay(alignment: .bottom) { if sheetRaised { Divider() } }
                .zIndex(2)
            GeometryReader { viewport in
                ScrollViewReader { scroll in
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: -SheetLayout.overlap) {
                            fixedOverview(height: viewport.size.height)
                                .allowsHitTesting(!sheetRaised)
                                .accessibilityHidden(sheetRaised)
                            requestSheet(scroll: scroll, height: viewport.size.height)
                                .zIndex(1)
                                .id(SheetAnchor.details)
                        }
                        .id(SheetAnchor.overview)
                    }
                    .coordinateSpace(name: SheetLayout.scrollSpace)
                    .background(sheetRaised ? Color.ppForeground : sky)
                    .onPreferenceChange(PPServiceHeaderKey.self) { sheetRaised = $0 }
                    .requestScrollBegan(settleEntrance)
                }
            }
        }
        .background(Color.ppForeground.ignoresSafeArea(edges: .bottom))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("service.request.detail")
        .task { await revealOnce() }
        .serviceViewerOnChange(of: suppressMotion) { if $0 { settleEntrance() } }
        .onDisappear { settleEntrance() }
    }

    @MainActor private func revealOnce() async {
        guard entrance == .waiting else { return }
        guard !suppressMotion else { settleEntrance(); return }
        // Match Order Details' first layout pass and stagger. SwiftUI cancels
        // this task when the focused request leaves the navigation stack.
        do {
            try await Task.sleep(nanoseconds: 30_000_000)
            guard !Task.isCancelled, entrance == .waiting, !suppressMotion else { settleEntrance(); return }
            entrance = .revealing
            try await Task.sleep(nanoseconds: 520_000_000)
            settleEntrance()
        } catch { settleEntrance() }
    }

    private func settleEntrance() {
        guard entrance != .settled else { return }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) { entrance = .settled }
    }

    private func requestSheet(scroll: ScrollViewProxy, height: CGFloat) -> some View {
        LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
            Section {
                VStack(alignment: .leading, spacing: PPSpace.base) {
                    // A fixed header must never strand large text behind the sheet.
                    if condensed(height) { referenceStrip }
                    if !showsIdentityInOverview(height) { identity }
                    details
                }
                .frame(maxWidth: 640 - 2 * PPSpace.base)
                .padding(.horizontal, PPSpace.base)
                .padding(.top, PPSpace.base)
                // Keep end clearance inside the section so its tracker stays pinned
                // through the last action, including while the keyboard is visible.
                .padding(.bottom, min(SheetLayout.scrollClearance, height * 0.25))
            } header: {
                VStack(spacing: 0) {
                    sheetHandle(scroll)
                    progress
                }
                .frame(maxWidth: .infinity)
                .background(sheetRaised ? Color.ppForeground : Color.clear)
            }
        }
        // Even a short Help pane needs enough travel to reach the upper stop.
        .frame(maxWidth: .infinity, minHeight: height, alignment: .top)
        .background {
            RoundedRectangle(cornerRadius: SheetLayout.radius, style: .continuous)
                .fill(Color.ppForeground)
                .shadow(color: contrast == .increased ? .clear : .black.opacity(scheme == .dark ? 0.16 : 0.06),
                        radius: 12, y: -5)
                .padding(.bottom, -SheetLayout.scrollClearance)
        }
        .background {
            GeometryReader { sheet in
                Color.clear.preference(key: PPServiceHeaderKey.self,
                    value: sheet.frame(in: .named(SheetLayout.scrollSpace)).minY <= 1)
            }
        }
        .requestEntrance(arrival, rise: 24, delay: 0.09, response: 0.44, damping: 0.92)
    }

    private func sheetHandle(_ scroll: ScrollViewProxy) -> some View {
        Button { moveSheet(to: sheetRaised ? .overview : .details, scroll: scroll) } label: {
            Capsule()
                .fill(contrast == .increased ? Color.ppTextSecondary : Color.ppSeparator)
                .frame(width: 40, height: 5)
                .offset(y: -7)
                .frame(width: 120, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.text("svc_detail"))
        .accessibilityValue(L10n.text(sheetRaised ? "Expanded" : "Collapsed"))
        .accessibilityIdentifier("service.request.sheetHandle")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: moveSheet(to: .details, scroll: scroll)
            case .decrement: moveSheet(to: .overview, scroll: scroll)
            @unknown default: break
            }
        }
        .highPriorityGesture(DragGesture(minimumDistance: 17, coordinateSpace: .global).onEnded { gesture in
            let delta = gesture.translation
            guard abs(delta.height) >= 17, abs(delta.height) > abs(delta.width) else { return }
            moveSheet(to: delta.height < 0 ? .details : .overview, scroll: scroll)
        })
    }

    private func moveSheet(to anchor: SheetAnchor, scroll: ScrollViewProxy) {
        settleEntrance()
        withAnimation(suppressMotion ? nil : .easeInOut(duration: 0.32)) {
            scroll.scrollTo(anchor, anchor: .top)
        }
    }

    private var progress: some View {
        Group {
            if let step {
                VStack(spacing: PPSpace.xs) {
                    milestones(step)
                        .animation(suppressMotion ? nil : .spring(response: 0.34, dampingFraction: 0.88), value: step)
                    if typeSize.isAccessibilitySize {
                        Text(request.historyStatus)
                            .font(PPAccessoryTypography.calloutBold)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityHidden(true)
                    }
                }
            } else {
                // A dispute or cancellation has no reliable last completed milestone.
                Label(request.historyStatus, systemImage: request.status == "disputed" ? "clock" : "info.circle")
                    .font(PPAccessoryTypography.headline)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, PPSpace.base)
        .padding(.bottom, compactOverview ? PPSpace.xs : PPSpace.md)
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
        .background(Color.ppForeground)
        .overlay(alignment: .bottom) { Divider() }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L10n.text("order_request_status_title"))
        .accessibilityIdentifier("service.request.progress")
    }

    @ViewBuilder private func fixedOverview(height: CGFloat) -> some View {
        let panel = overview(height: height)
        if #available(iOS 17.0, *) {
            panel.visualEffect { content, geometry in
                let top = geometry.frame(in: .scrollView(axis: .vertical)).minY
                return content.offset(y: -top)
            }
        } else {
            panel.modifier(PPRequestLegacyPin(space: SheetLayout.scrollSpace))
        }
    }

    private func overview(height: CGFloat) -> some View {
        let compact = condensed(height)
        return VStack(spacing: PPSpace.md) {
            if !compact {
                referenceStrip
                    .foregroundStyle(contrast == .increased ? Color.ppTextPrimary : Color.ppTextSecondary)
                    .requestEntrance(arrival, rise: 8, response: 0.34)
            }
            VStack(spacing: PPSpace.xs) {
                Text(request.historyStatus)
                    .font(compact ? PPAccessoryTypography.title : PPOrderMissionTypography.display(31))
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("service.request.status")
                if showsIdentityInOverview(height) { identity }
            }
            .requestEntrance(arrival, rise: 12, delay: 0.02, response: 0.36)
            if !compact {
                scene
                    .frame(maxWidth: min(430, height * 0.63))
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, PPSpace.base)
        .padding(.bottom, SheetLayout.overlap + (compact ? PPSpace.sm : PPSpace.base))
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
        .background(sky)
    }

    // Both placements use the same text width, so long names move as one full
    // bilingual label instead of truncating or displacing the progress tracker.
    private var identity: some View {
        Text(serviceIdentity)
            .font(PPOrderMissionTypography.headline(17))
            .foregroundStyle(contrast == .increased ? Color.ppTextPrimary : Color.ppTextSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .background {
                GeometryReader { geometry in
                    Color.clear
                        .onAppear { identityHeight = geometry.size.height }
                        .serviceViewerOnChange(of: geometry.size.height) { identityHeight = $0 }
                }
            }
            .accessibilityLabel(spokenIdentity)
    }

    private var serviceTitle: String {
        request.title.isEmpty ? L10n.text("order_history_service_request") : request.title
    }

    private var serviceIdentity: String {
        guard !request.business.isEmpty else { return serviceTitle }
        return "\u{2068}\(serviceTitle)\u{2069} · \u{2068}\(request.business)\u{2069}"
    }

    private var spokenIdentity: String {
        guard !request.business.isEmpty else { return serviceTitle }
        return serviceTitle + ". " + L10n.text("svc_provider") + " " + request.business
    }

    @ViewBuilder private var referenceStrip: some View {
        let reference = PPRequestReference(id: request.id)
        if let date = request.updated {
            let update = Text(L10n.format("svc_updated_at", L10n.startDate(date)))
                .font(PPOrderMissionTypography.caption(14))
            let stacked = VStack(alignment: .leading, spacing: PPSpace.xs) {
                reference
                update
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .multilineTextAlignment(.leading)
            if #available(iOS 16.0, *), typeSize < .xxLarge {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: PPSpace.sm) {
                        reference.fixedSize()
                        Spacer(minLength: 0)
                        update.fixedSize()
                    }
                    stacked
                }
            } else {
                stacked
            }
        } else {
            reference.frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // Keep the storefront crop fixed while the shop and pet-care scene swap sides in RTL.
    private var scene: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let side = width * 0.30
            HStack(alignment: .bottom, spacing: 0) {
                Image("OrderNeighbourhood")
                    .resizable()
                    .frame(width: side * 2, height: side * 2)
                    .frame(width: side, height: side, alignment: .bottomTrailing)
                    .clipped()
                    .environment(\.layoutDirection, .leftToRight)
                    .requestEntrance(arrival, rise: 8, delay: 0.05, scale: 0.95)
                if step != nil {
                    let span = width * 0.26
                    ZStack {
                        Path { path in
                            path.move(to: CGPoint(x: 0, y: span * 0.50))
                            path.addQuadCurve(to: CGPoint(x: span, y: span * 0.50),
                                              control: CGPoint(x: span / 2, y: 0))
                        }
                        .stroke(statusColor.opacity(contrast == .increased ? 0.8 : 0.45),
                                style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [3, 5]))
                        .requestEntrance(arrival, rise: 4, delay: 0.08)
                        marker
                            .requestEntrance(arrival, rise: -10, delay: 0.11, response: 0.38,
                                             damping: 0.80, scale: 0.86)
                    }
                    .frame(width: span, height: span * 0.50)
                    .padding(.bottom, width * 0.075)
                } else {
                    Spacer(minLength: 0)
                }
                Image(decorative: "ServiceRequestPetCare")
                    .resizable()
                    .scaledToFit()
                    .flipsForRightToLeftLayoutDirection(true)
                    .padding(.horizontal, width * 0.016)
                    .frame(width: width * 0.44, height: width * 0.27)
                    .requestEntrance(arrival, rise: 8, delay: 0.07, scale: 0.95)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
        .aspectRatio(3, contentMode: .fit)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private var marker: some View {
        let ink = PPOrderStatusContrastingForegroundColor(
            UIColor(statusColor), UITraitCollection(userInterfaceStyle: scheme == .dark ? .dark : .light))
        return Image(systemName: request.status == "completed" ? "checkmark" : "pawprint.fill")
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(Color(uiColor: ink))
            .frame(width: 32, height: 32)
            .background(statusColor, in: Circle())
            .overlay(Circle().strokeBorder(sky, lineWidth: 2))
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: PPSpace.base) {
            if let completion {
                Button { onReview(completion) } label: {
                    Label(L10n.text("svc_rate_provider"), systemImage: "star")
                        .font(PPAccessoryTypography.bodyBold)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(Color.ppAccentText)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PPServiceViewerPressStyle())
                .disabled(pending)
                .accessibilityIdentifier("service.request.review")
            }
            if !request.outcome.isEmpty {
                Label(request.outcome, systemImage: "info.circle")
                    .fixedSize(horizontal: false, vertical: true)
            }
            if hasActions { panes }
            if !helpSelected {
                PPRequestFacts(request: request, provider: false, detail: true)
            }

            // Keep the action owner mounted through tab changes and snapshots.
            // A late revision must still invalidate a draft or finish a pending write.
            PPRequestActions(request: request, provider: false, onBusy: onBusy,
                             presentation: helpSelected || !hasActions ? .help : .summary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func milestones(_ current: Int) -> some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Stage.allCases, id: \.self) { stage in
                let index = stage.rawValue
                VStack(spacing: PPSpace.xs) {
                    stageIcon(index, current)
                        .background(Color.ppForeground)
                        .frame(maxWidth: .infinity)
                        .background {
                            HStack(spacing: 0) {
                                Rectangle().fill(index <= current ? statusColor : Color.ppBorder)
                                    .opacity(stage == .sent ? 0 : 1)
                                Rectangle().fill(index < current ? statusColor : Color.ppBorder)
                                    .opacity(stage == .done ? 0 : 1)
                            }
                            .frame(height: contrast == .increased ? 3 : 2)
                            .accessibilityHidden(true)
                        }
                    if !typeSize.isAccessibilitySize {
                        stageText(stage.titleKey, index, current)
                            .multilineTextAlignment(.center)
                    }
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(L10n.text(stage.titleKey))
                .accessibilityValue(index == current ? request.historyStatus
                    : L10n.text(index < current ? "Completed" : "Pending"))
                .accessibilityAddTraits(index == current ? .isSelected : [])
            }
        }
    }

    @ViewBuilder private func stageIcon(_ index: Int, _ current: Int) -> some View {
        Group {
            if index == current {
                if current != Stage.done.rawValue && !suppressMotion {
                    // Keep the clock local to the current paw. Never derive lifecycle progress from time.
                    TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { tick in
                        let phase = tick.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2.2) / 2.2
                        let breath = 0.5 - 0.5 * cos(phase * 2 * Double.pi)
                        marker
                            .scaleEffect(1 + CGFloat(breath) * 0.055)
                            .background {
                                Circle().stroke(statusColor.opacity(0.48 - 0.36 * breath), lineWidth: 1.5)
                                    .scaleEffect(1 + CGFloat(breath) * 0.28)
                            }
                    }
                } else {
                    marker
                }
            } else {
                Image(systemName: index < current ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(index < current ? Color.ppTextPrimary : Color.ppTextSecondary)
            }
        }
        .frame(width: 44, height: 44)
        .accessibilityHidden(true)
    }

    private func stageText(_ key: String, _ index: Int, _ current: Int) -> some View {
        Text(L10n.text(key))
            .font(index == current ? PPAccessoryTypography.calloutBold : PPAccessoryTypography.callout)
            .foregroundStyle(index == current ? Color.ppTextPrimary : Color.ppTextSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var panes: some View {
        Group {
            if typeSize >= .xxLarge {
                VStack(spacing: PPSpace.xxs) { paneButtons }
            } else {
                HStack(spacing: PPSpace.xxs) { paneButtons }
            }
        }
        .padding(PPSpace.xs)
        .background(Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
        .disabled(pending)
        .opacity(pending ? 0.6 : 1)
    }

    @ViewBuilder private var paneButtons: some View {
        pane("order_neighbourhood_summary", help: false)
        pane("order_neighbourhood_help", help: true)
    }

    private func pane(_ key: String, help: Bool) -> some View {
        let selected = helpSelected == help
        let shape = RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous)
        return Button { showsHelp = help } label: {
            Text(L10n.text(key))
                .font(PPAccessoryTypography.subheadlineBold)
                .foregroundStyle(selected || contrast == .increased ? Color.ppTextPrimary : Color.ppTextSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(PPSpace.xs)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background {
                    if selected {
                        shape.fill(Color.ppForeground)
                            .overlay(shape.strokeBorder(contrast == .increased ? Color.ppTextPrimary : Color.ppBorder))
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(help ? "service.request.help" : "service.request.summary")
    }
}

@available(iOS 15.0, *)
private struct PPCustomerRequestHistory: View {
    let focusID: String?
    let expectedActor: String
    let onBack: () -> Void
    let onOpen: (String?) -> Void
    let onBusy: (Bool) -> Void
    @State private var completion: PPServiceCompletion?
    @State private var entrance: PPRequestEntrance = .waiting
    @State private var offeredCompletion = false
    @State private var rows: [PPServiceRequestItem] = []
    @State private var listener: Any?
    @State private var authHandle: AuthStateDidChangeListenerHandle?
    @State private var error: String?
    @State private var limit = 30
    @State private var loading = true
    @State private var token = UUID()
    @State private var pendingIDs = Set<String>()
    private var focused: Bool { focusID != nil }

    private func setBusy(_ busy: Bool, id: String) {
        if busy { pendingIDs.insert(id) } else { pendingIDs.remove(id) }
        onBusy(!pendingIDs.isEmpty)
    }

    var body: some View {
        // Keep the listener on a stable container as loading gives way to details.
        VStack(spacing: 0) {
            if focused, !loading, error == nil, let item = rows.first, item.id == focusID {
                PPServiceRequestDetail(request: item, header: header, entrance: $entrance, pending: !pendingIDs.isEmpty,
                    onBusy: { setBusy($0, id: item.id) },
                    completion: PPServiceCompletion(item, actorUID: expectedActor),
                    onReview: { completion = $0 })
                    .id(item.id)
            } else {
                history
            }
        }
        .background(Color.ppBackground.ignoresSafeArea())
        .foregroundStyle(Color.ppTextPrimary)
        .font(PPAccessoryTypography.body)
        .tint(Color.ppPrimary)
        .multilineTextAlignment(.leading)
        .sheet(item: $completion) { target in
            PPServiceCompletionSheet(completion: target, onClose: { completion = nil })
                .environment(\.layoutDirection, Language.isRTL() ? .rightToLeft : .leftToRight)
                .environment(\.locale, PPServiceViewerL10n.locale)
        }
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

    private var history: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                LazyVStack(alignment: .leading, spacing: PPSpace.base) {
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
                        PPServiceRequestRow(request: item, provider: false,
                            onOpen: { onOpen(item.id) }, onBusy: { setBusy($0, id: item.id) })
                    }
                    if !focused && !loading && error == nil && rows.count >= limit {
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
    }

    private var header: some View {
        HStack(spacing: PPSpace.sm) {
            headerButton("chevron.backward", label: "Back", action: onBack)
            Text(PPServiceViewerL10n.text(focused ? "svc_detail" : "svc_mine"))
                .font(PPAccessoryTypography.headline)
                .accessibilityAddTraits(.isHeader)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: PPSpace.sm)
            if focused {
                headerButton("list.bullet.rectangle", label: "svc_mine") { onOpen(nil) }
            }
        }
        .frame(maxWidth: 640)
        .padding(.horizontal, PPSpace.screenMargin)
        .padding(.vertical, PPSpace.sm)
    }

    private func headerButton(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
        return Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(Color.ppTextPrimary)
                .frame(width: 44, height: 44)
                .background(shape.fill(Color.ppSurfaceElevated))
                .overlay(shape.strokeBorder(Color.ppSurfaceBorder))
                .contentShape(shape)
        }
        .buttonStyle(PPServiceViewerPressStyle())
        .accessibilityLabel(PPServiceViewerL10n.text(label))
        .disabled(!pendingIDs.isEmpty)
        .opacity(pendingIDs.isEmpty ? 1 : 0.45)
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
            completion = nil
            pendingIDs.removeAll()
            onBusy(false)
            loading = false
            error = PPServiceViewerL10n.text("svc_signin")
            return
        }
        loading = true
        let generation = token
        listener = ServicesManager.sharedInstance().listenCustomerHistory(limit, requestID: focusID) { raw, issue in
            guard generation == token, actor.uid == Auth.auth().currentUser?.uid else { return }
            loading = false
            error = issue?.localizedDescription
            rows = raw.compactMap { PPServiceRequestItem(dict: $0) }.filter {
                $0.customerUID == expectedActor && (focusID == nil || $0.id == focusID)
            }
            guard let focusID, let item = rows.first, item.id == focusID, issue == nil,
                  item.status == "completed" else {
                completion = nil
                return
            }
            // Cache metadata can change during editing. Keep an offline draft, but
            // never open a success sheet from an unconfirmed completion.
            guard item.serverConfirmed else { return }
            guard let target = PPServiceCompletion(item, actorUID: expectedActor) else {
                completion = nil
                return
            }
            if let current = completion, current != target { completion = nil }
            if !offeredCompletion && pendingIDs.isEmpty {
                offeredCompletion = true
                completion = target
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

private struct PPServiceLocationPicker: UIViewControllerRepresentable {
    struct Options: Identifiable {
        let id = UUID()
        let addresses: [PPAddressModel]
        let selected: PPAddressModel?
    }

    let options: Options
    let onDeleteSelection: (String) -> Void
    let onSelect: (PPAddressModel) -> Void

    final class Coordinator: NSObject, AddressFormVCDelegate {
        let onSelect: (PPAddressModel) -> Void
        init(onSelect: @escaping (PPAddressModel) -> Void) { self.onSelect = onSelect }
        func addressFormVC(_ controller: AddressFormVC, didSaveAddress address: PPAddressModel) {
            onSelect(address)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(onSelect: onSelect) }

    func makeUIViewController(context: Context) -> UIViewController {
        if options.addresses.isEmpty {
            let form = AddressFormVC(address: nil)
            form.addressFormPresent = .sheet
            form.delegate = context.coordinator
            return UINavigationController(rootViewController: form)
        }
        let picker = PPSelectAddressVC(options: options.addresses, title: PPServiceViewerL10n.text("svc_location"),
                                       row: nil, presentationStyle: .sheet) { value in
            if let address = value as? PPAddressModel { onSelect(address) }
        }
        picker.usesServiceLocation = true
        picker.selectedOption = options.selected
        picker.onSelectedAddressDeleted = onDeleteSelection
        return picker
    }

    func updateUIViewController(_ controller: UIViewController, context: Context) {}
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
    @State private var address: PPAddressModel?
    @State private var locationPicker: PPServiceLocationPicker.Options?
    @State private var loadingAddresses = false
    @State private var addressLoadFailed = false
    @AccessibilityFocusState private var locationFocused: Bool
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
        address != nil || petChoice != .none || !notes.isEmpty || wantsTime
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
        .sheet(item: $locationPicker, onDismiss: { locationFocused = true }) { options in
            PPServiceLocationPicker(options: options, onDeleteSelection: { deletedID in
                guard verifyOwner(), deletedID == address?.documentID else { return }
                address = nil
                submissionError = nil
            }) { picked in
                guard verifyOwner(), !stopped, !picked.documentID.isEmpty,
                      picked.userID == target.ownerUID || picked.userID.isEmpty else { return }
                address = picked
                addressLoadFailed = false
                submissionError = nil
            }
        }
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
                    PPPeekabooMedia(kind: .photo)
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
                if missingPet {
                    issue(PPServiceViewerL10n.text("svc_pet_unavailable"))
                } else if let submissionError {
                    issue(submissionError)
                }
                Button(action: submit) {
                    actionLabel(submitting ? "service_request_sending" : "service_request_submit", symbol: "paperplane.fill")
                }
                .buttonStyle(PPServiceViewerPressStyle())
                .disabled(submitting || missingPet || address == nil || loadingAddresses)
                .opacity(missingPet || address == nil || loadingAddresses ? 0.55 : 1)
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

    private var locationSection: some View {
        let actionKey = address == nil ? "svc_choose_location" : "Change"
        return Button(action: chooseAddress) {
            VStack(alignment: .leading, spacing: PPSpace.xs) {
                choiceRow("svc_location", symbol: "mappin.and.ellipse",
                          value: PPServiceViewerL10n.text(loadingAddresses ? "Loading" : actionKey),
                          indicator: "chevron.forward")
                if let address {
                    Text(address.displayName)
                        .font(PPAccessoryTypography.body)
                        .foregroundStyle(Color.ppTextPrimary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if addressLoadFailed {
                    Text(PPServiceViewerL10n.text("svc_location_load_failed"))
                        .font(PPAccessoryTypography.callout)
                        .foregroundStyle(Color.ppAccentText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, PPSpace.base)
            .padding(.vertical, PPSpace.sm)
            .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(loadingAddresses)
        .accessibilityFocused($locationFocused)
        .accessibilityIdentifier("service.request.location")
    }

    private var careDetails: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            locationSection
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

    private var petMenuItems: [PPMenuHelperItem] {
        var items = [PPMenuHelperItem(id: "none", title: PPServiceViewerL10n.text("svc_no_pet"),
                                      isSelected: petChoice == .none)]
        if missingPet {
            items.append(PPMenuHelperItem(id: "missing", title: PPServiceViewerL10n.text("svc_pet_missing"),
                                          isSelected: true, isDisabled: true))
        }
        items += pets.map { PPMenuHelperItem(id: "pet." + $0.petID, title: $0.name,
                                             systemImage: "pawprint", isSelected: petChoice == .saved($0.petID)) }
        items.append(PPMenuHelperItem(id: "manual", title: PPServiceViewerL10n.text("svc_manual"),
                                      systemImage: "pencil", isSelected: petChoice == .manual))
        if petLoadFailed {
            items.append(PPMenuHelperItem(id: "reload", title: PPServiceViewerL10n.text("svc_reload_pets"),
                                          systemImage: "arrow.clockwise"))
        }
        return items
    }

    private func chooseAddress() {
        guard locationPicker == nil, !loadingAddresses, !submitting, !stopped, verifyOwner() else { return }
        editing = nil
        locationFocused = false
        addressLoadFailed = false
        loadingAddresses = true
        PPAddressesManager.shared().getAllAddresses { choices, error in
            DispatchQueue.main.async {
                loadingAddresses = false
                guard verifyOwner(), !stopped else { return }
                guard error == nil, let choices else {
                    addressLoadFailed = true
                    locationFocused = true
                    return
                }
                // Reopening and cancelling must never silently substitute an edited address.
                if let prior = address, !choices.contains(where: {
                    $0.documentID == prior.documentID && locationFingerprint($0) == locationFingerprint(prior)
                }) {
                    address = nil
                }
                locationPicker = .init(addresses: choices, selected: address)
            }
        }
    }

    private var petSection: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            PPMenuHelper(sections: { [PPMenuHelperSection(id: "pets", items: petMenuItems)] },
                         accessibilityLabel: PPServiceViewerL10n.text("svc_choose_pet"),
                         accessibilityValue: petChoice == .none ? PPServiceViewerL10n.text("svc_no_pet") : petLabel,
                         accessibilityIdentifier: "service.request.petChoice",
                         onSelect: { item in
                switch item.id {
                case "none": petChoice = .none
                case "manual": petChoice = .manual
                case "reload": loadPets()
                default:
                    if let pet = pets.first(where: { "pet." + $0.petID == item.id }) { petChoice = .saved(pet.petID) }
                }
            }) {
                choiceRow("svc_pet", symbol: "pawprint.fill", value: petLabel, indicator: "chevron.up.chevron.down")
            }
            .serviceViewerOnChange(of: petChoice) { choice in
                editing = choice == .manual ? .name : nil
                submissionError = nil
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

    // The parent dismisses on actor changes. Also clear private inputs if a
    // callback observes the changed account before that dismissal completes.
    private func verifyOwner() -> Bool {
        guard ServicesManager.sharedInstance().currentAuthenticatedUserID() != target.ownerUID else { return true }
        locationPicker = nil
        address = nil
        pets = []
        petChoice = .none
        petName = ""
        wantsTime = false
        notes = ""
        submissionError = nil
        stopBooking(PPServiceViewerL10n.text("service_request_account_changed"), restricted: true)
        return false
    }

    private func loadPets() {
        guard !loadingPets, !stopped, verifyOwner() else { return }
        loadingPets = true
        petLoadFailed = false
        UserManager.shared().fetchPetProfilesForCurrentUser { profiles, error in
            DispatchQueue.main.async {
                loadingPets = false
                guard !stopped, verifyOwner() else { return }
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
        guard !submitting, verifyOwner() else { return }
        let manager = ServicesManager.sharedInstance()
        editing = nil
        priceState = .checking
        errorFocused = false
        quoteFocused = false
        manager.previewCareRequest(target.id, provider: target.providerUID) { data, error in
            guard case .checking = priceState, verifyOwner() else { return }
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

    // Match serviceLocationText's ordered UTF-8 JSON in serviceRequestCommand.
    private func locationFingerprint(_ value: PPAddressModel) -> String? {
        let fields = [value.addressLine1, value.addressLine2 ?? "", value.postalCode,
                      String(value.cityID), String(value.stateID)]
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        guard let bytes = try? encoder.encode(fields) else { return nil }
        return SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    }

    private func submit() {
        guard !submitting, !loadingAddresses, let address, !address.documentID.isEmpty, let quote, verifyOwner() else { return }
        editing = nil
        errorFocused = false
        let manager = ServicesManager.sharedInstance()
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
        let petID = selectedPet
        guard let fingerprint = locationFingerprint(address) else {
            showError(PPServiceViewerL10n.text("svc_location_unavailable"))
            return
        }
        let intent = [target.ownerUID, target.id, target.providerUID, quoteID, address.documentID,
                      fingerprint, petID, pet, message, time?.stringValue ?? ""]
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
        let commandID = pendingID ?? UUID().uuidString
        submitting = true
        submissionError = nil
        UserDefaults.standard.set(commandID, forKey: key)
        manager.submitCareRequest(target.id, provider: target.providerUID, addressID: address.documentID,
                                  addressFingerprint: fingerprint, petID: petID,
                                  name: pet, notes: message, preferredMs: time,
                                  quoteID: quoteID, commandID: commandID) { requestID, error in
            submitting = false
            guard verifyOwner() else { return }
            func clearAttempt() {
                if UserDefaults.standard.string(forKey: key) == commandID {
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
                case -43:
                    clearAttempt()
                    self.address = nil
                    showError(PPServiceViewerL10n.text("svc_location_unavailable"))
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
                    if petID.isEmpty {
                        stopBooking(PPServiceViewerL10n.text("svc_offer_unavailable"))
                    } else {
                        // Creation checks the pet after the offer. Recheck the
                        // offer separately before asking to change the pet.
                        submissionError = PPServiceViewerL10n.text("svc_pet_unavailable")
                        priceState = .idle
                        loadPets()
                        preview()
                    }
                case FunctionsErrorCode.invalidArgument.rawValue:
                    clearAttempt()
                    if let time, time.doubleValue <= Date().timeIntervalSince1970 * 1000 {
                        showError(PPServiceViewerL10n.text("svc_future"))
                    } else {
                        showError(error.localizedDescription)
                    }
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
