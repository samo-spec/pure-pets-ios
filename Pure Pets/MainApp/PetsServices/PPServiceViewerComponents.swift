import SwiftUI
import UIKit

struct PPServiceViewerPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.78 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.985 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.88),
                       value: configuration.isPressed)
    }
}

struct PPServiceViewerTopBar: View {
    let onClose: () -> Void
    let onShare: () -> Void
    let canShare: Bool
    var onPhoto = false
    var title: String = PPServiceViewerL10n.text("service_view_default_title")

    var body: some View {
        HStack(spacing: PPSpace.md) {
            Button(action: onClose) {
                Image(systemName: "chevron.backward")
                    .font(.system(size: 18, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .background(onPhoto ? Color.ppSurface : Color.clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(PPServiceViewerL10n.text("Back"))

            if onPhoto {
                Spacer(minLength: 0)
            } else {
                Text(title)
                    .font(PPAccessoryTypography.subheadlineBold)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(true)
            }

            Button(action: onShare) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 18, weight: .medium))
                    .frame(width: 44, height: 44)
                    .background(onPhoto ? Color.ppSurface : Color.clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(PPServiceViewerL10n.text("Share"))
            .disabled(!canShare)
            .opacity(canShare ? 1 : 0)
            .accessibilityHidden(!canShare)
        }
        .foregroundStyle(Color.ppTextPrimary)
        .buttonStyle(PPServiceViewerPressStyle())
        .padding(.horizontal, PPSpace.base)
        .padding(.vertical, 6)
        .background {
            if !onPhoto { Color.ppSurface.ignoresSafeArea(edges: .top) }
        }
    }
}

@available(iOS 15.0, *)
struct PPServiceViewerMedia: View {
    let snapshot: PPServiceViewerSnapshot
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page = 0
    @State private var viewing = false

    private func photo(_ url: String, full: Bool) -> some View {
        PPAccessoryRemoteImageView(
            urlString: url,
            blurHash: url == snapshot.imageURL ? snapshot.blurHash : nil,
            contentMode: full ? .fit : .fill,
            accessibilityLabel: snapshot.title,
            displaySize: full ? CGSize(width: 1600, height: 1600) : CGSize(width: 1100, height: 860),
            fadeDuration: reduceMotion ? 0 : 0.2
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .id(url)
    }

    @ViewBuilder private func item(_ url: String, full: Bool) -> some View {
        if full {
            photo(url, full: true)
        } else {
            Button { viewing = true } label: {
                photo(url, full: false).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(PPServiceViewerL10n.text("ppsvc_showPhoto") + ", " + snapshot.title)
        }
    }

    @ViewBuilder private func pages(full: Bool) -> some View {
        let urls = snapshot.info.photos
        if urls.count > 1 {
            TabView(selection: $page) {
                ForEach(urls.indices, id: \.self) { index in
                    item(urls[index], full: full).tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: full ? .always : .never))
            .indexViewStyle(.page(backgroundDisplayMode: .always))
            .overlay(alignment: .bottomTrailing) {
                if !full {
                    Text(PPServiceViewerL10n.format("ppsvc_photo_index",
                        PPServiceViewerL10n.number(Double(page + 1)),
                        PPServiceViewerL10n.number(Double(urls.count))))
                        .font(PPAccessoryTypography.captionBold)
                        .foregroundStyle(Color.ppTextPrimary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color.ppSurface, in: Capsule())
                        .padding(.trailing, PPSpace.base)
                        .padding(.bottom, 38)
                        .allowsHitTesting(false)
                }
            }
        } else if let url = urls.first {
            item(url, full: full)
        }
    }

    var body: some View {
        pages(full: false)
            .sheet(isPresented: $viewing) {
                VStack(spacing: 0) {
                    Button { viewing = false } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 17, weight: .semibold))
                            .frame(width: 44, height: 44)
                    }
                    .foregroundStyle(Color.ppTextPrimary)
                    .accessibilityLabel(PPServiceViewerL10n.text("ppsvc_close"))
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.horizontal, PPSpace.base)
                    .padding(.top, PPSpace.sm)
                    pages(full: true)
                }
                .background(Color.ppSurface.ignoresSafeArea())
            }
    }
}

@available(iOS 15.0, *)
struct PPServiceViewerPrice: View {
    let snapshot: PPServiceViewerSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(snapshot.price)
                .font(PPAccessoryTypography.price)
                .foregroundStyle(Color.ppTextPrimary)
            if !snapshot.info.priceUnit.isEmpty {
                Text(snapshot.info.priceUnit)
                    .font(PPAccessoryTypography.callout)
                    .foregroundStyle(Color.ppTextSecondary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityLabel([PPServiceViewerL10n.text("ppsvc_price"), snapshot.price, snapshot.info.priceUnit]
            .filter { !$0.isEmpty }.joined(separator: ", "))
    }
}

@available(iOS 15.0, *)
struct PPServiceViewerIntroduction: View {
    let snapshot: PPServiceViewerSnapshot
    let showsPrice: Bool
    let onReviews: () -> Void
    @Environment(\.dynamicTypeSize) private var size

    private var stateKey: String {
        if snapshot.availableDateText != nil && !snapshot.service.isDisabled &&
            !snapshot.service.isBlocked && !snapshot.service.isDeleted { return "ppsvc_upcoming" }
        return snapshot.isLive ? "Serv_Available" : "service_view_unavailable_banner"
    }

    private var reviewText: String {
        switch snapshot.reviewCount {
        case 0: return PPServiceViewerL10n.text("ppsvc_none")
        case 1: return PPServiceViewerL10n.text("ppsvc_one_review")
        default: return PPServiceViewerL10n.format("service_note_review_count",
            PPServiceViewerL10n.number(Double(snapshot.reviewCount)))
        }
    }

    private var reviews: some View {
        Button(action: onReviews) {
            HStack(spacing: 5) {
                if snapshot.reviewCount > 0 && snapshot.ratingValue > 0 {
                    Image(systemName: "star.fill").font(.system(size: 14)).accessibilityHidden(true)
                    Text(PPServiceViewerL10n.number(snapshot.ratingValue, decimals: 1))
                        .accessibilityLabel(PPServiceViewerL10n.format("service_note_rating_format",
                            PPServiceViewerL10n.number(snapshot.ratingValue, decimals: 1)))
                }
                Text(reviewText).underline()
            }
            .font(PPAccessoryTypography.calloutBold)
            .foregroundStyle(Color.ppTextPrimary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(PPServiceViewerPressStyle())
    }

    @ViewBuilder private var status: some View {
        if !snapshot.serviceTypeText.isEmpty {
            Text(snapshot.serviceTypeText)
                .font(PPAccessoryTypography.bodyBold)
                .foregroundStyle(Color.ppAccentText)
        }
        if !size.isAccessibilitySize { Spacer(minLength: PPSpace.sm) }
        HStack(spacing: 6) {
            Circle().fill(stateKey == "Serv_Available" ? Color.ppSuccess : Color.ppTextSecondary)
                .frame(width: 7, height: 7).accessibilityHidden(true)
            Text(PPServiceViewerL10n.text(stateKey))
                .font(PPAccessoryTypography.calloutBold)
                .foregroundStyle(Color.ppTextSecondary)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if size.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) { status }
            } else {
                HStack(spacing: PPSpace.sm) { status }
            }
            Text(snapshot.title)
                .font(.custom("Beiruti-Bold", size: 35, relativeTo: .largeTitle))
                .foregroundStyle(Color.ppTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if showsPrice {
                if size.isAccessibilitySize || snapshot.price.count > 15 {
                    PPServiceViewerPrice(snapshot: snapshot)
                    reviews
                } else {
                    HStack(spacing: PPSpace.md) {
                        PPServiceViewerPrice(snapshot: snapshot).layoutPriority(1)
                        Spacer(minLength: 0)
                        reviews
                    }
                }
            } else {
                reviews
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// Measure the actual localized chips so long Arabic labels wrap without clipping.
// SwiftUI mirrors the layout's coordinates for right-to-left environments.
@available(iOS 16.0, *)
private struct PPServiceSpecialtyFlow: Layout {
    private func layout(width: CGFloat, subviews: Subviews) -> (points: [CGPoint], size: CGSize) {
        var points: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, used: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(ProposedViewSize(width: width.isFinite ? width : nil, height: nil))
            if x > 0 && x + size.width > width {
                y += line + 8
                line = 0
                x = 0
            }
            points.append(CGPoint(x: x, y: y))
            line = max(line, size.height)
            used = max(used, x + size.width)
            x += size.width + 8
        }
        return (points, CGSize(width: min(width, used), height: y + line))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        layout(width: proposal.width ?? .infinity, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = layout(width: bounds.width, subviews: subviews)
        for (view, point) in zip(subviews, result.points) {
            view.place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y),
                       anchor: .topLeading, proposal: ProposedViewSize(width: bounds.width, height: nil))
        }
    }
}

@available(iOS 15.0, *)
struct PPServiceViewerFacts: View {
    let snapshot: PPServiceViewerSnapshot
    @Environment(\.dynamicTypeSize) private var size

    private func label(_ key: String, icon: String? = nil) -> some View {
        HStack(spacing: PPSpace.sm) {
            if let icon {
                Image(systemName: icon).frame(width: 20).accessibilityHidden(true)
            }
            Text(PPServiceViewerL10n.text(key))
        }
        .font(PPAccessoryTypography.body)
        .foregroundStyle(Color.ppTextSecondary)
    }

    private func row(_ key: String, value: String, icon: String? = nil) -> some View {
        Group {
            if size.isAccessibilitySize || value.count > 26 {
                VStack(alignment: .leading, spacing: 4) {
                    label(key, icon: icon)
                    Text(value)
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: PPSpace.md) {
                    label(key, icon: icon)
                    Spacer(minLength: 0)
                    Text(value).multilineTextAlignment(.trailing)
                }
            }
        }
        .font(PPAccessoryTypography.bodyBold)
        .foregroundStyle(Color.ppTextPrimary)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var specialties: some View {
        let names = snapshot.info.specialties
        if !names.isEmpty {
            VStack(alignment: .leading, spacing: PPSpace.sm) {
                label("ppsvc_specialties", icon: "tag")
                if #available(iOS 16.0, *), !size.isAccessibilitySize {
                    PPServiceSpecialtyFlow {
                        ForEach(names, id: \.self) { name in
                            Text(name)
                                .font(PPAccessoryTypography.callout)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: 10))
                        }
                    }
                } else {
                    Text(names.joined(separator: Language.isRTL() ? "، " : ", "))
                        .font(PPAccessoryTypography.body)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .foregroundStyle(Color.ppTextPrimary)
            .accessibilityElement(children: .combine)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PPSpace.md) {
            if let date = snapshot.availableDateText {
                row("ppsvc_availability", value: date, icon: "calendar")
            }
            if !snapshot.info.audience.isEmpty {
                row("ppsvc_audience", value: snapshot.info.audience, icon: "pawprint")
            }
            specialties
            if !snapshot.info.facts.isEmpty {
                if snapshot.availableDateText != nil || !snapshot.info.audience.isEmpty ||
                    !snapshot.info.specialties.isEmpty { Divider() }
                ForEach(snapshot.info.facts, id: \.label) { fact in
                    row(fact.label, value: fact.value)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

@available(iOS 15.0, *)
struct PPServiceViewerProvider: View {
    let snapshot: PPServiceViewerSnapshot
    let isLoading: Bool
    let isSignedIn: Bool
    let error: String?
    let inlineRetry: Bool
    let onRetry: () -> Void

    private var subtitle: String {
        if isLoading { return PPServiceViewerL10n.text("service_view_provider_loading") }
        if let error { return error }
        if !isSignedIn && snapshot.isLive { return PPServiceViewerL10n.text("service_note_contact_sign_in") }
        if isSignedIn && !snapshot.hasContact { return PPServiceViewerL10n.text("ppsvc_no_phone") }
        return PPServiceViewerL10n.text("ppsvc_provider")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: PPSpace.md) {
                avatar.accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(snapshot.ownerName)
                            .font(PPAccessoryTypography.headline)
                            .foregroundStyle(Color.ppTextPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        if snapshot.ownerVerified {
                            Image(systemName: "checkmark.seal.fill")
                                .foregroundStyle(Color.ppAccentText)
                                .accessibilityLabel(PPServiceViewerL10n.text("service_view_provider_verified"))
                        }
                    }
                    if subtitle != snapshot.ownerName {
                        Text(subtitle)
                            .font(PPAccessoryTypography.callout)
                            .foregroundStyle(Color.ppTextSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .accessibilityElement(children: .combine)
            if inlineRetry {
                Button(action: onRetry) {
                    Text(PPServiceViewerL10n.text("ppsvc_retry"))
                        .font(PPAccessoryTypography.calloutBold)
                        .frame(minHeight: 44)
                }
                .foregroundStyle(Color.ppAccentText)
                .buttonStyle(PPServiceViewerPressStyle())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var avatar: some View {
        if let url = snapshot.ownerAvatarURL, !url.isEmpty {
            PPAccessoryRemoteImageView(
                urlString: url, blurHash: nil, contentMode: .fill,
                accessibilityLabel: snapshot.ownerName, isAvatar: true,
                fallbackInitials: snapshot.ownerName, cacheKey: snapshot.ownerID,
                displaySize: CGSize(width: 96, height: 96)
            )
            .frame(width: 48, height: 48)
            .clipShape(Circle())
        } else {
            Image(systemName: "person.crop.circle")
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(Color.ppTextSecondary)
                .frame(width: 48, height: 48)
                .background(Color.ppBackground, in: Circle())
        }
    }
}

struct PPServiceViewerRecovery: View {
    let message: String
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: PPSpace.xs) {
            Label(message, systemImage: "exclamationmark.circle")
                .font(PPAccessoryTypography.callout)
                .foregroundStyle(Color.ppTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: action) {
                Text(PPServiceViewerL10n.text("Retry"))
                    .font(PPAccessoryTypography.calloutBold)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .foregroundStyle(Color.ppAccentText)
            .buttonStyle(PPServiceViewerPressStyle())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .multilineTextAlignment(.leading)
    }
}

struct PPServiceViewerRatingStars: View {
    let rating: Double

    var body: some View {
        HStack(spacing: PPSpace.xs) {
            ForEach(0..<5) { index in
                let remaining = rating - Double(index)
                Image(systemName: remaining >= 0.75 ? "star.fill" :
                    (remaining >= 0.25 ? "star.leadinghalf.filled" : "star"))
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(remaining >= 0.25 ? Color.ppAccentText : Color.ppTextSecondary)
            }
        }
        .accessibilityHidden(true)
    }
}

struct PPServiceViewerReviewRow: View {
    let item: PPServiceViewerReviewItem
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
          HStack(alignment: .top, spacing: PPSpace.md) {
            if let avatar = item.userAvatarURL, !avatar.isEmpty,
               !dynamicTypeSize.isAccessibilitySize {
                PPAccessoryRemoteImageView(
                    urlString: avatar, blurHash: nil, contentMode: .fill,
                    accessibilityLabel: item.userName, isAvatar: true,
                    fallbackInitials: item.userName, cacheKey: item.id,
                    displaySize: CGSize(width: 72, height: 72))
                    .frame(width: 36, height: 36).clipShape(Circle())
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: PPSpace.xs) {
                Text(item.userName.isEmpty ? PPServiceViewerL10n.text("service_view_review_anonymous") : item.userName)
                    .font(PPAccessoryTypography.bodyBold)
                    .foregroundStyle(Color.ppTextPrimary)
                PPServiceViewerRatingStars(rating: Double(item.rating))
                Text(PPServiceViewerL10n.format("service_note_rating_format",
                        PPServiceViewerL10n.number(Double(item.rating))))
                    .font(PPAccessoryTypography.caption)
                    .foregroundStyle(Color.ppTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
          }

            if !item.text.isEmpty {
                Text(item.text)
                    .font(PPAccessoryTypography.body)
                    .foregroundStyle(Color.ppTextPrimary)
                    .lineSpacing(3)
                    .textSelection(.enabled)
            }
            if let date = item.createdAt {
                Text(PPServiceViewerL10n.date(date))
                    .font(PPAccessoryTypography.caption)
                    .foregroundStyle(Color.ppTextSecondary)
            } else if !item.date.isEmpty {
                Text(item.date)
                    .font(PPAccessoryTypography.caption)
                    .foregroundStyle(Color.ppTextSecondary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .multilineTextAlignment(.leading)
        .padding(.vertical, PPSpace.base)
    }
}

enum PPServiceContactAction: Equatable {
    case none, signIn, loading, openingChat, chat, retry

    var label: String {
        switch self {
        case .none: return ""
        case .signIn: return PPServiceViewerL10n.text("service_note_sign_in_contact")
        case .loading: return PPServiceViewerL10n.text("service_note_contact_loading")
        case .openingChat: return PPServiceViewerL10n.text("ppsvc_chat_opening")
        case .chat: return PPServiceViewerL10n.text("ppsvc_chat")
        case .retry: return PPServiceViewerL10n.text("ppsvc_retry")
        }
    }
}

@available(iOS 15.0, *)
struct PPServiceViewerActionBar: View {
    let snapshot: PPServiceViewerSnapshot
    let action: PPServiceContactAction
    let inline: Bool
    let onTap: () -> Void

    private var control: some View {
        Button(action: onTap) {
            HStack(spacing: PPSpace.sm) {
                if (action == .loading || action == .openingChat) {
                    ProgressView().tint(Color.ppTextSecondary)
                } else if action == .chat {
                    Image(systemName: "bubble.left.fill").accessibilityHidden(true)
                }
                Text(action.label)
                    .font(PPAccessoryTypography.bodyBold)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, PPSpace.md)
            .padding(.vertical, PPSpace.sm)
            .frame(maxWidth: .infinity, minHeight: PPBottomDecisionBarGeometry.controlHeight)
            .foregroundStyle((action == .loading || action == .openingChat) ? Color.ppTextSecondary : Color.white)
            .background((action == .loading || action == .openingChat) ? Color.ppSecondarySurface : Color.ppPrimary,
                        in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
        }
        .disabled((action == .loading || action == .openingChat))
        .buttonStyle(PPServiceViewerPressStyle())
    }

    var body: some View {
        if inline {
            control
        } else {
            HStack(spacing: PPSpace.base) {
                PPServiceViewerPrice(snapshot: snapshot).layoutPriority(1)
                control
            }
            .padding(.horizontal, PPSpace.screenMargin)
            .padding(.top, PPSpace.md)
            .padding(.bottom, PPSpace.sm)
            .frame(maxWidth: 880)
            .frame(maxWidth: .infinity)
            .background {
                Color.ppSurface
                    .overlay(alignment: .top) {
                        Rectangle().fill(Color.ppSurfaceBorder).frame(height: 1)
                    }
                    .ignoresSafeArea(edges: .bottom)
            }
        }
    }
}

@available(iOS 15.0, *)
@MainActor
struct PPServiceCompletionSheet: View {
    @StateObject private var store: PPServiceViewerStore
    let onClose: () -> Void

    init(completion: PPServiceCompletion, onClose: @escaping () -> Void) {
        _store = StateObject(wrappedValue: PPServiceViewerStore(completion: completion))
        self.onClose = onClose
    }

    var body: some View {
        PPServiceViewerReviewComposer(store: store, onClose: onClose)
            .onAppear { store.load() }
            .onDisappear { store.stop() }
            .accessibilityIdentifier("service.completion.sheet")
    }
}

@available(iOS 15.0, *)
struct PPServiceViewerReviewComposer: View {
    @ObservedObject var store: PPServiceViewerStore
    let onClose: () -> Void
    @FocusState private var commentFocused: Bool
    @AccessibilityFocusState private var errorFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showCheck = false

    private var titleKey: String {
        if store.completionRequest != nil { return "svc_completion_title" }
        return store.hasExistingReview ? "service_note_edit_review" : "service_review_composer_title"
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: PPSpace.base) {
                Text(PPServiceViewerL10n.text(titleKey))
                    .font(PPAccessoryTypography.title)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button {
                    commentFocused = false
                    onClose()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .disabled(store.isSubmittingReview)
                .accessibilityLabel(PPServiceViewerL10n.text("Close"))
            }
            .padding(.horizontal, PPSpace.lg)
            .padding(.top, PPSpace.md)

            if store.reviewSucceeded {
                success
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: store.completionRequest == nil ? PPSpace.xl : PPSpace.base) {
                            if let completion = store.completionRequest {
                                completionHeader(completion)
                            } else if let title = store.snapshot?.title {
                                Text(title)
                                    .font(PPAccessoryTypography.bodyBold)
                                    .foregroundStyle(Color.ppTextSecondary)
                            }
                            if store.completionRequest != nil && (store.isLoadingService || store.reviewerChecking) {
                                ProgressView(PPServiceViewerL10n.text("service_note_review_checking"))
                                    .font(PPAccessoryTypography.body)
                                    .frame(maxWidth: .infinity)
                            } else if let access = store.reviewAccessMessage {
                                Text(access)
                                    .font(PPAccessoryTypography.body)
                                    .foregroundStyle(Color.ppTextSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                if store.completionRequest != nil && store.serviceError != nil {
                                    Button(PPServiceViewerL10n.text("svc_retry")) { store.refresh() }
                                        .font(PPAccessoryTypography.bodyBold)
                                        .frame(minHeight: 44)
                                        .foregroundStyle(Color.ppAccentText)
                                } else if !store.isSignedIn && store.completionRequest == nil {
                                    Button(action: { store.onRequestSignIn?() }) {
                                        Text(PPServiceViewerL10n.text("service_review_sign_in_action"))
                                            .font(PPAccessoryTypography.bodyBold)
                                            .frame(minHeight: 44)
                                    }
                                    .foregroundStyle(Color.ppAccentText)
                                }
                            } else if store.isLoadingOwnReview {
                                ProgressView(PPServiceViewerL10n.text("service_note_review_loading"))
                                    .font(PPAccessoryTypography.body)
                                    .tint(Color.ppPrimary)
                            } else if store.ownReviewChecked {
                                ratingSelection
                                commentInput
                                if store.completionRequest != nil {
                                    Text(PPServiceViewerL10n.text("svc_review_public"))
                                        .font(PPAccessoryTypography.callout)
                                        .foregroundStyle(Color.ppTextSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }

                            if let error = store.reviewError {
                                Label(error, systemImage: "exclamationmark.circle")
                                    .font(PPAccessoryTypography.body)
                                    .foregroundStyle(Color.ppTextPrimary)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .accessibilityFocused($errorFocused)
                                    .id("review-error")
                                if !store.ownReviewChecked {
                                    Button(action: store.prepareReview) {
                                        Text(PPServiceViewerL10n.text("service_note_reload_review"))
                                            .font(PPAccessoryTypography.calloutBold)
                                            .frame(minHeight: 44)
                                    }
                                    .foregroundStyle(Color.ppAccentText)
                                }
                            }
                        }
                        .frame(maxWidth: 640, alignment: .leading)
                        .frame(maxWidth: .infinity)
                        .padding(PPSpace.lg)
                    }
                    .serviceReviewKeyboardDismissal()
                    .serviceViewerOnChange(of: store.reviewError) { error in
                        guard let error else { return }
                        commentFocused = false
                        proxy.scrollTo("review-error", anchor: .center)
                        errorFocused = true
                        UIAccessibility.post(notification: .announcement, argument: error)
                    }
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if store.completionRequest == nil || (store.ownReviewChecked && store.reviewAccessMessage == nil) {
                        submitAction
                    }
                }
            }
        }
        .foregroundStyle(Color.ppTextPrimary)
        .background(Color.ppBackground.ignoresSafeArea())
        .multilineTextAlignment(.leading)
        .interactiveDismissDisabled(store.isSubmittingReview)
        .onAppear { store.prepareReview() }
        .serviceViewerOnChange(of: store.isSignedIn) { signedIn in
            if signedIn { store.prepareReview() }
        }
        .serviceViewerOnChange(of: store.reviewerAllowed) { allowed in
            if allowed && !store.ownReviewChecked { store.prepareReview() }
        }
        .serviceViewerOnChange(of: store.reviewText) { _ in store.reviewDraftChanged() }
        .serviceViewerOnChange(of: store.reviewRating) { _ in store.reviewDraftChanged() }
        .serviceViewerOnChange(of: store.isSubmittingReview) { submitting in
            if submitting { commentFocused = false }
        }
    }

    private func completionHeader(_ request: PPServiceCompletion) -> some View {
        let provider = request.provider.trimmingCharacters(in: .whitespacesAndNewlines)
        let question = provider.isEmpty
            ? PPServiceViewerL10n.text("svc_completion_question_generic")
            : PPServiceViewerL10n.format("svc_completion_question", "\u{2068}\(provider)\u{2069}")
        let identity = [request.title, request.pet].filter { !$0.isEmpty }
            .map { "\u{2068}\($0)\u{2069}" }.joined(separator: " · ")
        return VStack(spacing: PPSpace.sm) {
            if !typeSize.isAccessibilitySize {
                PPProviderSpotlightArtwork(asset: nil)
                    .frame(width: 152, height: 88)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 36, weight: .bold))
                            .foregroundStyle(Color.ppSuccess)
                            .background(Circle().fill(Color.ppBackground).padding(-3))
                            .scaleEffect(reduceMotion || showCheck ? 1 : 0.65)
                            .opacity(reduceMotion || showCheck ? 1 : 0)
                            .onAppear {
                                withAnimation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.82)) {
                                    showCheck = true
                                }
                            }
                    }
                    .accessibilityHidden(true)
            }
            Text(question)
                .font(PPAccessoryTypography.title)
                .accessibilityAddTraits(.isHeader)
            if !identity.isEmpty {
                Text(identity)
                    .font(PPAccessoryTypography.body)
                    .foregroundStyle(Color.ppTextSecondary)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
    }

    private var ratingSelection: some View {
        VStack(alignment: store.completionRequest == nil ? .leading : .center, spacing: PPSpace.sm) {
            if store.completionRequest == nil {
                Text(PPServiceViewerL10n.text("service_note_your_rating"))
                    .font(PPAccessoryTypography.headline)
            }

            HStack(spacing: PPSpace.xs) {
                ForEach(1...5, id: \.self) { value in
                    Button {
                        guard !store.isSubmittingReview else { return }
                        store.reviewRating = value
                        UISelectionFeedbackGenerator().selectionChanged()
                    } label: {
                        Image(systemName: value <= store.reviewRating ? "star.fill" : "star")
                            .font(.system(size: 26, weight: .regular))
                            .foregroundStyle(value <= store.reviewRating
                                ? Color.ppAccentText : Color.ppTextSecondary)
                            .frame(minWidth: 44, minHeight: 48)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel(PPServiceViewerL10n.format("service_note_rate_action",
                        PPServiceViewerL10n.number(Double(value))))
                    .accessibilityAddTraits(store.reviewRating == value ? .isSelected : [])
                }
            }
            .buttonStyle(PPServiceViewerPressStyle())
            .disabled(store.isSubmittingReview)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(PPServiceViewerL10n.text("service_note_your_rating"))

            Text(store.reviewRating == 0
                ? PPServiceViewerL10n.text("service_note_rating_choose")
                : PPServiceViewerL10n.format("service_note_rating_format",
                    PPServiceViewerL10n.number(Double(store.reviewRating))))
                .font(PPAccessoryTypography.callout)
                .foregroundStyle(Color.ppTextSecondary)
        }
        .frame(maxWidth: .infinity, alignment: store.completionRequest == nil ? .leading : .center)
    }

    private var commentInput: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            HStack(alignment: .firstTextBaseline) {
                Text(PPServiceViewerL10n.text("service_note_review_comment"))
                    .font(PPAccessoryTypography.headline)
                Spacer(minLength: PPSpace.sm)
                if commentFocused {
                    Button(PPServiceViewerL10n.text("Done")) { commentFocused = false }
                        .font(PPAccessoryTypography.calloutBold)
                        .foregroundStyle(Color.ppAccentText)
                        .frame(minWidth: 44, minHeight: 44)
                }
            }
            TextEditor(text: $store.reviewText)
                .font(PPAccessoryTypography.body)
                .frame(minHeight: store.completionRequest == nil ? 140 : 104)
                .padding(PPSpace.sm)
                .background(Color.ppSurface,
                            in: RoundedRectangle(cornerRadius: PPCorner.medium))
                .overlay {
                    RoundedRectangle(cornerRadius: PPCorner.medium)
                        .stroke(commentFocused ? Color.ppAccentText : Color.ppTextSecondary, lineWidth: 1)
                }
                .tint(Color.ppAccentText)
                .focused($commentFocused)
                .disabled(store.isSubmittingReview)
                .accessibilityLabel(PPServiceViewerL10n.text("service_note_review_comment"))
            Text(PPServiceViewerL10n.format("service_note_review_remaining",
                PPServiceViewerL10n.number(Double(max(0, 600 - store.reviewText.utf16.count)))))
                .font(PPAccessoryTypography.caption)
                .foregroundStyle(Color.ppTextSecondary)
                .accessibilityHidden(true)
            if store.reviewText.utf16.count > 600 {
                Text(PPServiceViewerL10n.text("service_note_review_too_long"))
                    .font(PPAccessoryTypography.callout)
                    .foregroundStyle(Color.ppTextPrimary)
            }
        }
    }

    private var submitAction: some View {
        Button {
            commentFocused = false
            store.submitReview()
        } label: {
            HStack(spacing: PPSpace.sm) {
                if store.isSubmittingReview { ProgressView().tint(.white) }
                Text(PPServiceViewerL10n.text(store.isSubmittingReview
                    ? "service_note_review_saving"
                    : store.hasExistingReview ? "service_note_update_review" : "service_review_submit"))
                    .font(PPAccessoryTypography.bodyBold)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            .padding(PPSpace.base)
            .frame(minHeight: 54)
            .foregroundStyle(Color.white)
            .background(Color.ppPrimary, in: RoundedRectangle(cornerRadius: PPCorner.medium))
            .opacity(store.reviewAccessMessage == nil && store.reviewRating > 0 && store.reviewText.utf16.count <= 600 ? 1 : 0.45)
        }
        .disabled(store.isSubmittingReview || store.isLoadingOwnReview
            || !store.ownReviewChecked || store.reviewAccessMessage != nil || store.reviewRating == 0
            || store.reviewText.utf16.count > 600)
        .buttonStyle(PPServiceViewerPressStyle())
        .padding(PPSpace.base)
        .frame(maxWidth: 680)
        .frame(maxWidth: .infinity)
        .background(Color.ppSurface.ignoresSafeArea(edges: .bottom))
    }

    private var success: some View {
      ScrollView {
        VStack(alignment: .leading, spacing: PPSpace.lg) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 48, weight: .light))
                .foregroundStyle(Color.ppAccentText)
                .accessibilityHidden(true)
            Text(PPServiceViewerL10n.text("service_note_review_saved"))
                .font(PPAccessoryTypography.hero)
                .accessibilityAddTraits(.isHeader)
            Text(PPServiceViewerL10n.text("service_review_success_subtitle"))
                .font(PPAccessoryTypography.body)
                .foregroundStyle(Color.ppTextSecondary)
            Button(action: onClose) {
                Text(PPServiceViewerL10n.text("Done"))
                    .font(PPAccessoryTypography.bodyBold)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .foregroundStyle(Color.white)
                    .background(Color.ppPrimary,
                                in: RoundedRectangle(cornerRadius: PPCorner.medium))
            }
            .buttonStyle(PPServiceViewerPressStyle())
        }
        .frame(maxWidth: 640, alignment: .leading)
        .padding(PPSpace.xl)
        .frame(maxWidth: .infinity)
      }
    }
}

private extension View {
    @ViewBuilder func serviceReviewKeyboardDismissal() -> some View {
        if #available(iOS 16.0, *) { self.scrollDismissesKeyboard(.interactively) }
        else { self }
    }
}

// Keep the current callback form on modern iOS and the supported iOS 15/16
// callback on those systems, without duplicating any model or lifecycle state.
@available(iOS 15.0, *)
private struct PPServiceViewerChange<Value: Equatable>: ViewModifier {
    let value: Value
    let action: (Value) -> Void

    @ViewBuilder func body(content: Content) -> some View {
        if #available(iOS 17.0, *) {
            content.onChange(of: value) { _, newValue in action(newValue) }
        } else {
            content.onChange(of: value, perform: action)
        }
    }
}

extension View {
    @available(iOS 15.0, *)
    func serviceViewerOnChange<Value: Equatable>(
        of value: Value, perform action: @escaping (Value) -> Void
    ) -> some View {
        modifier(PPServiceViewerChange(value: value, action: action))
    }
}
