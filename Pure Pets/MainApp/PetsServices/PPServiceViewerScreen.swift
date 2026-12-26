import SwiftUI
import UIKit
import FirebaseAuth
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
    @State private var requestReadError = false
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
        requestReadError = false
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
            requestReadError = error != nil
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
        let isAr = Language.isRTL()
        let currentUID = ServicesManager.sharedInstance().currentAuthenticatedUserID() ?? ""
        let isProvider = !currentUID.isEmpty && snapshot.ownerID == currentUID
        return VStack(alignment: .leading, spacing: PPSpace.base) {
            PPServiceViewerProvider(
                snapshot: snapshot, isLoading: store.isLoadingOwner, isSignedIn: store.isSignedIn,
                error: store.ownerError, inlineRetry: store.canRetryOwner && action != .retry,
                onRetry: store.retryOwner
            )
            if let receiptID, !isProvider {
                if let current = serviceRequests.first(where: { $0.id == receiptID }) {
                    Label(PPServiceViewerL10n.text(current.status == "requested" ? "svc_received" : "svc_" + current.status),
                          systemImage: "checkmark.circle.fill")
                        .font(.headline).foregroundStyle(Color.ppAccentText)
                }
                PPCustomerRequestsEntry(focusID: receiptID)
                Button(PPServiceViewerL10n.text("svc_done")) { self.receiptID = nil }
                    .frame(minHeight: 44)
            } else if snapshot.isLive && store.isSignedIn && !isProvider && !currentUID.isEmpty && !snapshot.ownerID.isEmpty {
                Button {
                    requestTarget = PPServiceRequestTarget(id: snapshot.serviceID, title: snapshot.title, ownerUID: currentUID, providerUID: snapshot.ownerID)
                } label: {
                    Label(PPServiceViewerL10n.text("service_request_title"), systemImage: "calendar.badge.plus")
                        .font(PPAccessoryTypography.bodyBold)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(Color.ppPrimary, in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
                }
                .buttonStyle(PPServiceViewerPressStyle())
            }
            if requestsLoading {
                ProgressView(PPServiceViewerL10n.text("svc_requests"))
            } else if requestReadError {
                PPServiceViewerRecovery(message: PPServiceViewerL10n.text("svc_unavailable"), action: startRequestsListener)
            } else if !serviceRequests.isEmpty {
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
                PPServiceRequestRow(request: req, provider: isProvider)
                    .padding(14)
                    .background(Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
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
    let title: String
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
        business = dict["providerName"] as? String ?? ""
        customer = dict["customerName"] as? String ?? ""
        outcome = [dict["resolutionNote"], dict["disputeReason"], dict["statusReason"]]
            .compactMap { $0 as? String }.first { !$0.isEmpty } ?? ""
        preferred = (dict["preferredDateMs"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue / 1000) }
        updated = (dict["updatedAtMs"] as? NSNumber).flatMap { $0.doubleValue > 0 ? Date(timeIntervalSince1970: $0.doubleValue / 1000) : nil }
        let amount = (dict["quotedPrice"] as? NSNumber)?.doubleValue ?? 0
        price = amount > 0 ? amount.formatted(.currency(code: dict["currency"] as? String ?? "QAR")) : ""
        self.status = (dict["status"] as? String) ?? "requested"
        self.revision = (dict["revision"] as? NSNumber)?.intValue ?? 1
        self.petName = (dict["petName"] as? String) ?? ""
        self.notes = (dict["notes"] as? String) ?? ""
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
private struct PPServiceRequestRow: View {
    let request: PPServiceRequestItem
    let provider: Bool
    @State private var action = ""
    @State private var revision = 0
    @State private var reason = ""
    @State private var busy = false
    @State private var failure: String?
    @AccessibilityFocusState private var errorFocus: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(PPServiceViewerL10n.text("svc_" + request.status, fallback: PPServiceViewerL10n.text("svc_detail")))
                .font(.subheadline.bold()).foregroundStyle(Color.ppAccentText)
            Text(request.title).font(.headline)
            let party = provider ? request.customer : request.business
            if !party.isEmpty { Label(party, systemImage: provider ? "person" : "building.2") }
            if !request.petName.isEmpty { Label(request.petName, systemImage: "pawprint") }
            if !request.price.isEmpty { Text(request.price).font(.body.weight(.medium)) }
            if let date = request.preferred {
                Label(PPServiceViewerL10n.text("svc_time") + " · " + date.formatted(date: .abbreviated, time: .shortened), systemImage: "calendar")
            }
            if !request.notes.isEmpty { Text(request.notes) }
            if !request.outcome.isEmpty { Label(request.outcome, systemImage: "info.circle") }
            if let updated = request.updated { Text(updated, style: .relative).font(.caption).foregroundStyle(.secondary) }
            Text("#" + String(request.id.suffix(8))).font(.caption.monospaced()).textSelection(.enabled)
            if let failure { Text(failure).foregroundStyle(.red).accessibilityFocused($errorFocus) }
            if busy {
                ProgressView(PPServiceViewerL10n.text("svc_pending"))
            } else if action.isEmpty {
                ForEach(request.actions(provider: provider), id: \.self) { op in
                    Button(PPServiceViewerL10n.text("svc_" + op)) {
                        action = op
                        revision = request.revision
                        failure = nil
                        reason = ""
                    }.buttonStyle(.bordered).frame(minHeight: 44)
                }
            } else {
                if action == "dispute" {
                    TextField(PPServiceViewerL10n.text("svc_reason"), text: $reason)
                        .textFieldStyle(.roundedBorder)
                }
                Button(PPServiceViewerL10n.text("svc_confirm") + " · " + PPServiceViewerL10n.text("svc_" + action), action: confirm)
                    .buttonStyle(.borderedProminent).tint(Color.ppPrimary)
                    .disabled(action == "dispute" && (reason.utf16.count > 600 || reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
                Button(PPServiceViewerL10n.text("svc_back")) { action = "" }.buttonStyle(.borderless).frame(minHeight: 44)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func confirm() {
        guard !busy else { return }
        guard revision == request.revision else {
            action = ""
            failure = PPServiceViewerL10n.text("svc_stale")
            return
        }
        busy = true
        ServicesManager.sharedInstance().transitionServiceRequestID(request.id, operation: action,
            expectedRevision: revision, reason: reason) { _, error in
            busy = false
            failure = error?.localizedDescription
            if error == nil { action = "" } else { errorFocus = true }
        }
    }
}

@available(iOS 15.0, *)
struct PPCustomerRequestsEntry: View {
    var focusID: String? = nil
    @State private var presented = false
    var body: some View {
        Button { presented = true } label: {
            Label(PPServiceViewerL10n.text(focusID == nil ? "svc_mine" : "svc_detail"), systemImage: "list.bullet.rectangle")
                .font(.body.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 46)
        }
        .buttonStyle(.bordered)
        .tint(Color.ppPrimary)
        .sheet(isPresented: $presented) {
            PPCustomerRequestHistory(focusID: focusID)
                .environment(\.layoutDirection, Language.isRTL() ? .rightToLeft : .leftToRight)
                .environment(\.locale, PPServiceViewerL10n.locale)
        }
    }
}

@available(iOS 15.0, *)
@objc(PPServiceRequestHistoryRouter)
@MainActor public final class PPServiceRequestHistoryRouter: NSObject {
    @objc(presentFrom:requestID:actorUID:)
    public static func present(from presenter: UIViewController, requestID: String, actorUID: String) {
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
    var expectedActor: String? = nil
    @State private var showAll = false
    @Environment(\.dismiss) private var dismiss
    @State private var rows: [PPServiceRequestItem] = []
    @State private var listener: Any?
    @State private var authHandle: AuthStateDidChangeListenerHandle?
    @State private var error: String?
    @State private var limit = 30
    @State private var loading = true
    @State private var token = UUID()
    var body: some View {
        NavigationView {
            List {
                if loading { ProgressView() }
                else if let error {
                    Text(error)
                    Button(PPServiceViewerL10n.text("svc_retry")) { load() }
                } else if rows.isEmpty { Text(PPServiceViewerL10n.text("svc_empty")) }
                ForEach(rows) { item in
                    PPServiceRequestRow(request: item, provider: false)
                        .padding(.vertical, 8)
                        .listRowBackground(item.id == focusID ? Color.ppPrimary.opacity(0.08) : Color.ppSecondarySurface)
                }
                if focusID != nil && !showAll {
                    Button(PPServiceViewerL10n.text("svc_mine")) { showAll = true; load() }
                } else if rows.count >= limit {
                    Button(PPServiceViewerL10n.text("svc_more")) { limit += 30; load() }
                }
            }
            .navigationTitle(PPServiceViewerL10n.text(focusID == nil || showAll ? "svc_mine" : "svc_detail"))
            .toolbar { ToolbarItem(placement: .confirmationAction) {
                Button(PPServiceViewerL10n.text("svc_done")) { dismiss() }
            } }
        }
        .navigationViewStyle(.stack)
        .onAppear {
            authHandle = Auth.auth().addStateDidChangeListener { _,_ in load() }
        }
        .onDisappear {
            if let authHandle { Auth.auth().removeStateDidChangeListener(authHandle) }
            authHandle = nil
            stop()
        }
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
              expectedActor == nil || expectedActor == actor.uid else {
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
}

@available(iOS 15.0, *)
private struct PPServiceRequestComposerSheet: View {
    let target: PPServiceRequestTarget
    let onSubmitted: (String) -> Void
    let onClose: () -> Void

    private struct Submission {
        let commandID: String
        let petID: String
        let preferred: NSNumber?
        let petName: String
        let notes: String
    }
    @State private var pets: [PPPetProfile] = []
    @State private var selectedPet = ""
    @State private var wantsTime = false
    @State private var preferred = Date().addingTimeInterval(3600)
    @State private var lastSubmission: Submission?
    @State private var petName = ""
    @State private var notes = ""
    @State private var quoteID = ""
    @State private var quotedBusiness = ""
    @State private var quotedTitle = ""
    @State private var quotedPrice = ""
    @State private var checking = false
    @State private var submitting = false
    @State private var errorText: String?
    @AccessibilityFocusState private var errorFocused: Bool
    @FocusState private var editing: Field?
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.verticalSizeClass) private var verticalSize
    @State private var errorRevision = 0
    private enum Field: Hashable { case name, notes }

    private var inlineAction: Bool {
        typeSize.isAccessibilitySize || verticalSize == .compact || editing != nil
    }

    var body: some View {
        NavigationView {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: PPSpace.lg) {
                        serviceSummary
                        careDetails.disabled(submitting)
                        if !quoteID.isEmpty, let errorText {
                            issue(errorText)
                        }
                        if inlineAction && !quoteID.isEmpty { sendButton }
                    }
                    .frame(maxWidth: 640, alignment: .leading)
                    .frame(maxWidth: .infinity)
                    .padding(PPSpace.lg)
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if !inlineAction && !quoteID.isEmpty {
                        sendButton
                            .frame(maxWidth: 640)
                            .padding(.horizontal, PPSpace.lg).padding(.vertical, PPSpace.sm)
                            .frame(maxWidth: .infinity)
                            .background(Color.ppSurface.ignoresSafeArea(edges: .bottom))
                    }
                }
                .serviceViewerOnChange(of: errorRevision) { _ in
                    guard errorText != nil, editing == nil else { return }
                    proxy.scrollTo("request-issue", anchor: .center)
                    errorFocused = true
                }
                .serviceViewerOnChange(of: quoteID) { id in
                    if !id.isEmpty && editing == nil {
                        proxy.scrollTo("request-service", anchor: .top)
                    }
                }
            }
            .background(Color.ppBackground.ignoresSafeArea())
            .foregroundStyle(Color.ppTextPrimary)
            .font(PPAccessoryTypography.body)
            .multilineTextAlignment(.leading)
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
            if quoteID.isEmpty && !checking { preview() }
            UserManager.shared().fetchPetProfilesForCurrentUser { people, _ in
                DispatchQueue.main.async {
                    guard Auth.auth().currentUser?.uid == target.ownerUID else { return }
                    pets = (people ?? []).filter { !$0.petID.isEmpty }
                }
            }
        }
    }

    private var serviceSummary: some View {
        VStack(alignment: .leading, spacing: PPSpace.md) {
            Text(quotedTitle.isEmpty ? target.title : quotedTitle)
                .font(PPAccessoryTypography.title)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if checking {
                HStack(spacing: PPSpace.sm) {
                    ProgressView().accessibilityHidden(true)
                    Text(PPServiceViewerL10n.text("svc_checking")).font(PPAccessoryTypography.callout)
                }
            } else if !quoteID.isEmpty {
                Label(quotedBusiness.isEmpty ? PPServiceViewerL10n.text("svc_provider") : quotedBusiness,
                      systemImage: "building.2")
                    .font(PPAccessoryTypography.subheadline).foregroundStyle(Color.ppTextSecondary)
                Text(quotedPrice).font(PPAccessoryTypography.headline).foregroundStyle(Color.ppAccentText)
                    .accessibilityLabel(PPServiceViewerL10n.text("svc_price") + " " + quotedPrice)
            } else if let errorText {
                Divider()
                issue(errorText)
                Button(action: preview) {
                    Label(PPServiceViewerL10n.text("svc_retry_quote"), systemImage: "arrow.clockwise")
                        .font(PPAccessoryTypography.bodyBold).foregroundStyle(Color.ppAccentText)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: PPCorner.medium))
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(PPSpace.base)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
        .id("request-service")
    }

    private func issue(_ message: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: PPSpace.sm) {
            Image(systemName: "exclamationmark.circle").foregroundStyle(Color.ppAccentText).accessibilityHidden(true)
            Text(message).font(PPAccessoryTypography.body).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityFocused($errorFocused)
        .id("request-issue")
    }

    private var careDetails: some View {
        VStack(alignment: .leading, spacing: PPSpace.base) {
            if !pets.isEmpty {
                VStack(alignment: .leading, spacing: PPSpace.sm) {
                    Text(PPServiceViewerL10n.text("svc_choose_pet")).font(PPAccessoryTypography.headline)
                    Picker(PPServiceViewerL10n.text("svc_pet"), selection: $selectedPet) {
                        Text(PPServiceViewerL10n.text("svc_manual")).tag("")
                        ForEach(pets, id: \.petID) { pet in Text(pet.name).tag(pet.petID) }
                    }
                    .pickerStyle(.menu).labelsHidden().frame(minHeight: 44)
                    .accessibilityLabel(PPServiceViewerL10n.text("svc_choose_pet"))
                }
            }
            if selectedPet.isEmpty {
                VStack(alignment: .leading, spacing: PPSpace.sm) {
                    Text(PPServiceViewerL10n.text("svc_pet")).font(PPAccessoryTypography.headline)
                    TextField(PPServiceViewerL10n.text("service_request_pet"), text: $petName)
                        .focused($editing, equals: .name)
                        .submitLabel(.next).onSubmit { editing = .notes }
                        .padding(.horizontal, PPSpace.md).frame(minHeight: 48)
                        .background(Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: PPCorner.medium))
                }
            }
            Divider()
            Toggle(isOn: $wantsTime) {
                Text(PPServiceViewerL10n.text("svc_time")).font(PPAccessoryTypography.headline)
            }
            .frame(minHeight: 44)
            if wantsTime {
                DatePicker(PPServiceViewerL10n.text("svc_time"), selection: $preferred, in: Date()...)
                    .datePickerStyle(.compact).labelsHidden()
                    .accessibilityLabel(PPServiceViewerL10n.text("svc_time"))
            }
            Divider()
            VStack(alignment: .leading, spacing: PPSpace.sm) {
                Text(PPServiceViewerL10n.text("svc_notes")).font(PPAccessoryTypography.headline)
                TextEditor(text: $notes)
                    .font(PPAccessoryTypography.body).frame(minHeight: 92)
                    .focused($editing, equals: .notes)
                    .padding(PPSpace.sm)
                    .overlay {
                        RoundedRectangle(cornerRadius: PPCorner.medium)
                            .stroke(editing == .notes ? Color.ppPrimary : Color.ppTextSecondary.opacity(0.35))
                            .allowsHitTesting(false)
                    }
                    .accessibilityLabel(PPServiceViewerL10n.text("svc_notes"))
                Text(PPServiceViewerL10n.format("svc_notes_count",
                    PPServiceViewerL10n.number(Double(notes.utf16.count)), PPServiceViewerL10n.number(1000)))
                    .font(PPAccessoryTypography.callout)
                    .foregroundStyle(notes.utf16.count > 1000 ? Color.red : Color.ppTextSecondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .tint(Color.ppPrimary)
        .padding(PPSpace.base)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
    }

    private var sendButton: some View {
        VStack(spacing: PPSpace.sm) {
            Text(PPServiceViewerL10n.text("svc_ask"))
                .font(PPAccessoryTypography.callout).foregroundStyle(Color.ppTextSecondary)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            Button(action: submit) {
                HStack(spacing: PPSpace.sm) {
                    if submitting { ProgressView().tint(.white).accessibilityHidden(true) }
                    Text(PPServiceViewerL10n.text(submitting ? "service_request_sending" : "service_request_submit"))
                        .font(PPAccessoryTypography.bodyBold).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, minHeight: 54)
                .foregroundStyle(Color.white)
                .background(Color.ppPrimary, in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
            }
            .buttonStyle(.plain).disabled(submitting || checking || quoteID.isEmpty)
        }
    }

    private func preview() {
        guard !checking, !submitting else { return }
        editing = nil
        let manager = ServicesManager.sharedInstance()
        guard manager.currentAuthenticatedUserID() == target.ownerUID else {
            showError(PPServiceViewerL10n.text("service_request_account_changed"))
            return
        }
        checking = true
        errorFocused = false
        errorText = nil
        quoteID = ""
        quotedTitle = ""
        quotedBusiness = ""
        quotedPrice = ""
        manager.previewCareRequest(target.id, provider: target.providerUID) { data, error in
            checking = false
            guard manager.currentAuthenticatedUserID() == target.ownerUID else {
                showError(PPServiceViewerL10n.text("service_request_account_changed"))
                return
            }
            guard error == nil, let data, let id = data["quoteID"] as? String, !id.isEmpty,
                  let price = data["quotedPrice"] as? NSNumber, CFGetTypeID(price) != CFBooleanGetTypeID(),
                  price.doubleValue.isFinite, price.doubleValue >= 0,
                  let currency = data["currency"] as? String, !currency.isEmpty else {
                showError(error?.localizedDescription ?? PPServiceViewerL10n.text("svc_quote_unavailable"))
                return
            }
            quotedTitle = data["serviceTitle"] as? String ?? ""
            quotedBusiness = data["providerName"] as? String ?? ""
            quotedPrice = price.doubleValue > 0
                ? price.doubleValue.formatted(.currency(code: currency).locale(PPServiceViewerL10n.locale))
                : PPServiceViewerL10n.text("svc_unknown")
            quoteID = id
        }
    }

    private func showError(_ message: String) {
        errorFocused = false
        errorText = message
        errorRevision += 1
    }

    private func submit() {
        guard !submitting, !checking, !quoteID.isEmpty else { return }
        editing = nil
        errorFocused = false
        let manager = ServicesManager.sharedInstance()
        guard manager.currentAuthenticatedUserID() == target.ownerUID else {
            showError(PPServiceViewerL10n.text("service_request_account_changed"))
            return
        }
        let pet = pets.first { $0.petID == selectedPet }?.name ?? petName.trimmingCharacters(in: .whitespacesAndNewlines)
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
        let attempt: Submission
        if let lastSubmission, lastSubmission.petName == pet, lastSubmission.notes == message, lastSubmission.petID == selectedPet, lastSubmission.preferred == time {
            attempt = lastSubmission
        } else {
            guard pendingID != nil || (time?.doubleValue ?? Double.greatestFiniteMagnitude) > Date().timeIntervalSince1970 * 1000 else {
                showError(PPServiceViewerL10n.text("svc_future"))
                return
            }
            attempt = Submission(commandID: pendingID ?? UUID().uuidString, petID: selectedPet, preferred: time, petName: pet, notes: message)
            lastSubmission = attempt
        }
        submitting = true
        errorText = nil
        UserDefaults.standard.set(attempt.commandID, forKey: key)
        manager.submitCareRequest(target.id, provider: target.providerUID, petID: attempt.petID, name: attempt.petName, notes: attempt.notes, preferredMs: attempt.preferred, quoteID: quoteID,
                                     commandID: attempt.commandID) { requestID, error in
            submitting = false
            if let error {
                let issue = error as NSError
                if issue.domain == "ServicesManager" && issue.code == FunctionsErrorCode.aborted.rawValue {
                    lastSubmission = nil
                    quoteID = ""
                    quotedTitle = ""
                    quotedBusiness = ""
                    quotedPrice = ""
                    if UserDefaults.standard.string(forKey: key) == attempt.commandID {
                        UserDefaults.standard.removeObject(forKey: key)
                    }
                    showError(PPServiceViewerL10n.text("svc_quote_changed"))
                } else {
                    showError(error.localizedDescription)
                }
            } else if let requestID, !requestID.isEmpty {
                if UserDefaults.standard.string(forKey: key) == attempt.commandID {
                    UserDefaults.standard.removeObject(forKey: key)
                }
                onSubmitted(requestID)
            } else {
                showError(PPServiceViewerL10n.text("service_request_failed"))
            }
        }
    }
}
