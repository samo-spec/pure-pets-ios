import SwiftUI

/// iOS 15 renderer for the marketplace migration. iOS 16 and newer use the
/// shared production `PPUniversalCardView` directly. This compatibility card
/// forwards every action to the same bridge and manager owners.
@available(iOS 15.0, *)
struct PPMarketplaceCompatibilityCard: View {
    let viewModel: PPUniversalCellViewModel
    let context: PPCellContext
    let layout: PPMarketplaceLayout
    let bridge: PPMarketplaceDataViewBridge

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AppStorage("PPShowProductProviders") private var showProductProviders = false
    @AppStorage("PPUserShowProductProviders") private var userShowProductProviders = true
    @State private var quantity = 0
    @State private var notificationLoading = false
    @State private var notificationRegistered = false
    @State private var isSavedForLater = false

    private var usesQuantity: Bool {
        PPUniversalCellSwiftUIBridge.usesQuantityControl(for: viewModel)
    }

    private var stockLimit: Int {
        max(0, PPUniversalCellSwiftUIBridge.stockLimit(for: viewModel))
    }

    private var isUnavailable: Bool {
        usesQuantity && stockLimit == 0
    }

    private var usesProductMedia: Bool {
        usesQuantity || viewModel.modelObject is PetAccessory ||
            context == .forMarket || context == .forFood || context == .forContextAccessory
    }

    private var usesContainedMedia: Bool {
        usesProductMedia || PPUniversalCellSwiftUIBridge.prefersContainedImage(for: viewModel)
    }

    private var mediaImageInset: CGFloat {
        usesContainedMedia && !usesProductMedia ? PPSpace.md : 0
    }

    private var metadataText: String? {
        PPUniversalCellSwiftUIBridge.metadataText(for: viewModel)
    }

    private var metadataSystemImage: String? {
        PPUniversalCellSwiftUIBridge.metadataSystemImage(for: viewModel)
    }

    private var showsMediaMeasurement: Bool {
        usesProductMedia && viewModel.modelObject is PetAccessory &&
            PPUniversalMediaMeasurement.canOverlay(
                text: metadataText, symbol: metadataSystemImage,
                dynamicTypeSize: dynamicTypeSize, compact: layout == .compact,
                hasCompetingNotices: !viewModel.badgeText.isEmpty,
                hasVideo: viewModel.isVideoMedia
            )
    }

    private var showsSaveForLater: Bool {
        context.rawValue == 1 || context.rawValue == 2
    }

    private var accentPalette: PPMarketplaceAccentPalette {
        PPMarketplaceAccentPalette(accent: bridge.accentColor)
    }

    var body: some View {
        layoutContent
        .background(
            Color.ppForeground,
            in: RoundedRectangle(cornerRadius: HomeVisualTokens.universalCardCorner, style: .continuous)
        )
        .clipShape(
            RoundedRectangle(cornerRadius: HomeVisualTokens.universalCardCorner, style: .continuous)
        )
        .overlay {
            RoundedRectangle(
                cornerRadius: HomeVisualTokens.universalCardCorner,
                style: .continuous
            )
            .strokeBorder(
                HomeVisualTokens.cardBorder(
                    colorScheme: colorScheme,
                    contrast: colorSchemeContrast
                ),
                lineWidth: HomeVisualTokens.cardBorderWidth(
                    contrast: colorSchemeContrast
                )
            )
        }
        .contentShape(
            RoundedRectangle(cornerRadius: HomeVisualTokens.universalCardCorner, style: .continuous)
        )
        .onTapGesture {
            bridge.open(item: viewModel)
        }
        .contextMenu { actionMenu }
        .onAppear(perform: synchronizeState)
        .onReceive(
            NotificationCenter.default.publisher(
                for: Notification.Name("CartUpdated")
            )
        ) { _ in
            refreshQuantity()
        }
        .onReceive(
            NotificationCenter.default.publisher(
                for: Notification.Name("PPSaveForLaterUpdatedNotification")
            )
        ) { _ in
            refreshSavedForLater()
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilitySummary)
        .accessibilityAction {
            bridge.open(item: viewModel)
        }
        .accessibilityAction(
            named: PPMarketplaceText.localized("Share")
        ) {
            bridge.share(item: viewModel)
        }
    }

    private var layoutContent: AnyView {
        if layout == .compact && !dynamicTypeSize.isAccessibilitySize {
            return AnyView(
                HStack(alignment: .top, spacing: 8) {
                    media.frame(width: 120).frame(minHeight: 140, maxHeight: .infinity)
                    information
                        .padding(.vertical, 8)
                        .padding(.trailing, 8)
                }
                .frame(minHeight: 140)
            )
        }
        return AnyView(
            VStack(alignment: .leading, spacing: 0) {
                media.frame(maxWidth: .infinity).frame(height: mediaHeight)
                information
                    .padding(8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        )
    }

    private struct MediaIdentity: Hashable {
        let scope: String
        let source: String
        let width: CGFloat
        let height: CGFloat
    }

    private var media: some View {
        (usesQuantity ? Color.ppSecondarySurface : Color(uiColor: .secondarySystemBackground))
            .overlay(alignment: .center) {
                Group {
                    if usesProductMedia {
                        AppFeedImageScope { scope in
                            PPMarketplaceAdaptiveProductMedia(
                                scope: scope, url: viewModel.imageURL, cacheKey: viewModel.modelID,
                                size: remoteImageSize, localImage: viewModel.image,
                                placeholder: viewModel.placeholder
                            )
                            .id(MediaIdentity(scope: scope,
                                              source: viewModel.imageURL ?? viewModel.modelID ?? "",
                                              width: remoteImageSize.width, height: remoteImageSize.height))
                        }
                    } else if let image = viewModel.image ?? viewModel.placeholder,
                       viewModel.imageURL?.isEmpty != false {
                        Image(uiImage: image)
                            .resizable()
                            .aspectRatio(contentMode: usesContainedMedia ? .fit : .fill)
                    } else {
                        AppRemoteImage(
                            urlString: viewModel.imageURL,
                            cacheKey: viewModel.modelID,
                            displaySize: remoteImageSize,
                            contentMode: usesContainedMedia ? .fit : .fill,
                            showsRetryAction: true
                        )
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                .padding(mediaImageInset)
            }
        .clipShape(PPUniversalMediaRoundedShape(topRadius: PPUniversalCardMetrics.mediaCornerRadius, bottomRadius: PPUniversalCardMetrics.mediaCornerRadius))
        .overlay(alignment: .topLeading) {
            if !viewModel.badgeText.isEmpty {
                Text(viewModel.badgeText)
                    .font(HomeFont.bold(11))
                    .foregroundStyle(accentPalette.onAccent)
                    .padding(.horizontal, PPSpace.sm)
                    .padding(.vertical, PPSpace.xs)
                    .background(
                        accentPalette.fill,
                        in: Capsule(style: .continuous)
                    )
                    .padding(PPSpace.sm)
            }
        }
        .overlay(alignment: .topTrailing) {
            leadingAction
                .padding(PPUniversalCardMetrics.utilityCornerInset)
        }
        .overlay(alignment: .bottomTrailing) {
            if showsMediaMeasurement, let text = metadataText, let symbol = metadataSystemImage {
                PPUniversalMediaMeasurementBadge(text: text, symbol: symbol)
                    .padding(6)
            } else if viewModel.isVideoMedia {
                Button {
                    bridge.playVideo(for: viewModel)
                } label: {
                    Label(
                        PPMarketplaceText.localized("marketplace_video"),
                        systemImage: "play.fill"
                    )
                    .labelStyle(.iconOnly)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Color.white)
                    .frame(width: 44, height: 44)
                    .background(.black.opacity(0.62), in: Circle())
                }
                .buttonStyle(.plain)
                .padding(PPSpace.sm)
                .accessibilityLabel(
                    PPMarketplaceText.localized("marketplace_play_video")
                )
            }
        }
    }

    @ViewBuilder
    private var leadingAction: some View {
        if showsSaveForLater {
            Button {
                if !isSavedForLater {
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                } else {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }
                bridge.toggleSaveForLater(for: viewModel)
                isSavedForLater.toggle()
            } label: {
                Image(systemName: isSavedForLater ? "bookmark.fill" : "bookmark")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(isSavedForLater ? Color(uiColor: bridge.accentColor) : Color.ppTextPrimary)
                    .frame(width: PPUniversalCardMetrics.minimumTouchTarget, height: PPUniversalCardMetrics.minimumTouchTarget)
                    .background(PPUniversalCardUtilitySurface(selected: isSavedForLater, tint: Color(uiColor: bridge.accentColor)))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: isSavedForLater)
            .accessibilityLabel(
                PPMarketplaceText.localized(
                    isSavedForLater
                        ? "saved_for_later_remove_action"
                        : "saved_for_later_add_action"
                )
            )
        } else if let modelID = viewModel.modelID, !modelID.isEmpty {
            PPMarketplaceCompatibilityFavorite(
                itemID: modelID,
                collection: PPUniversalCellSwiftUIBridge.favoritesCollection(
                    for: context
                ),
                isRightToLeft: PPUniversalCellSwiftUIBridge.isRightToLeft(),
                accentColor: bridge.accentColor
            )
            .frame(width: 44, height: 44)
            .background(PPUniversalCardUtilitySurface())
        }
    }

    private var information: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(viewModel.title)
                .font(.custom("Beiruti-Bold", size: 18, relativeTo: .headline))
                .foregroundStyle(Color.ppMarketplaceTextPrimary)
                .multilineTextAlignment(.leading)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : (layout == .focus ? 3 : 2))
                .minimumScaleFactor(0.85)
                .fixedSize(horizontal: false, vertical: true)

            if !viewModel.subtitle.isEmpty {
                Text(viewModel.subtitle)
                    .font(HomeFont.footnote())
                    .foregroundStyle(Color.ppMarketplaceTextSecondary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : (layout == .focus ? 3 : 2))
            }

            if !viewModel.location.isEmpty {
                Label(viewModel.location, systemImage: "mappin.and.ellipse")
                    .font(HomeFont.footnote())
                    .foregroundStyle(Color.ppMarketplaceTextSecondary)
                    .lineLimit(1)
            }

            let showsInlineStockBadge = !viewModel.availabilityText.isEmpty
            let stockTone = PPUniversalStockAvailabilityBadge.tone(
                from: PPUniversalCellSwiftUIBridge.availabilityTone(for: viewModel, context: context)
            )

            if (viewModel.variantInfoText?.isEmpty == false) || (!showsMediaMeasurement && metadataText?.isEmpty == false) {
                HStack(alignment: .center, spacing: 4) {
                    if let variantInfo = viewModel.variantInfoText, !variantInfo.isEmpty {
                        Text(variantInfo)
                            .font(HomeFont.bold(11.5))
                            .foregroundStyle(usesQuantity ? Color.ppPrimary : Color(uiColor: bridge.accentColor))
                            .lineLimit(1)
                    }

                    if (viewModel.variantInfoText?.isEmpty == false), !showsMediaMeasurement, let meta = metadataText, !meta.isEmpty {
                        Text("•")
                            .foregroundStyle(Color.ppMarketplaceTextSecondary.opacity(0.45))
                    }

                    if !showsMediaMeasurement, let meta = metadataText, !meta.isEmpty {
                        if let icon = metadataSystemImage, !icon.isEmpty {
                            Label(meta, systemImage: icon)
                                .foregroundStyle(Color.ppMarketplaceTextSecondary)
                                .lineLimit(1)
                        } else {
                            Text(meta)
                                .foregroundStyle(Color.ppMarketplaceTextSecondary)
                                .lineLimit(1)
                        }
                    }
                }
                .font(HomeFont.caption1())
                .lineLimit(1)
            }

            VStack(alignment: .leading, spacing: 2) {
                if dynamicTypeSize.isAccessibilitySize && showsInlineStockBadge {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(viewModel.priceText)
                            .font(.custom("Beiruti-Bold", size: layout == .focus ? 25 : 23, relativeTo: .title2))
                            .foregroundStyle(Color.ppMarketplaceTextPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        PPUniversalStockAvailabilityBadge(
                            text: viewModel.availabilityText,
                            tone: stockTone,
                            compact: layout == .compact,
                            singleLine: false
                        )
                    }
                } else {
                    HStack(alignment: .center, spacing: 6) {
                        Text(viewModel.priceText)
                            .font(.custom("Beiruti-Bold", size: layout == .focus ? 25 : 23, relativeTo: .title2))
                            .foregroundStyle(Color.ppMarketplaceTextPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                            .fixedSize(horizontal: true, vertical: false)

                        Spacer(minLength: 4)

                        if showsInlineStockBadge {
                            PPUniversalStockAvailabilityBadge(
                                text: viewModel.availabilityText,
                                tone: stockTone,
                                compact: layout == .compact,
                                singleLine: true
                            )
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                if viewModel.hasOffer, !viewModel.discountText.isEmpty {
                    Text(viewModel.discountText)
                        .font(HomeFont.bold(12))
                        .foregroundStyle(Color(uiColor: bridge.accentColor))
                        .lineLimit(1)
                }
            }
            .padding(.top, 5)
            .overlay(alignment: .top) {
                PPUniversalFadedHairline(tint: Color.ppSeparator)
            }

            if !usesQuantity {
                Spacer(minLength: 2)
            }

            let showsPriceToCTASeparator = !(showProductProviders && userShowProductProviders)
            action
                .padding(.top, showsPriceToCTASeparator ? 7 : (usesQuantity ? 1 : 0))
                .padding(.bottom, 0)
                .overlay(alignment: .top) {
                    if showsPriceToCTASeparator {
                        PPUniversalFadedHairline(tint: Color.ppSeparator)
                    }
                }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var action: some View {
        if usesQuantity {
            if isUnavailable {
                notifyAction
            } else if quantity > 0 {
                quantityStepper
            } else {
                addToCartAction
            }
        } else {
            Button {
                bridge.open(item: viewModel)
            } label: {
                HStack(spacing: PPSpace.sm) {
                    Text(PPMarketplaceText.localized("marketplace_view_details"))
                    Spacer(minLength: PPSpace.sm)
                    Image(systemName: "arrow.forward")
                        .flipsForRightToLeftLayoutDirection(true)
                        .accessibilityHidden(true)
                }
                .font(HomeFont.bold(13))
                .foregroundStyle(Color(uiColor: bridge.accentColor))
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, minHeight: 34)
                .background(
                    Color(uiColor: bridge.accentColor).opacity(0.10),
                    in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                )
            }
            .buttonStyle(.plain)
        }
    }

    private var actionHeight: CGFloat {
        PPProductCardActionMetrics.height(for: dynamicTypeSize)
    }

    private func actionLabel(title: String, symbol: String, loading: Bool = false) -> some View {
        PPProductCardActionLabel(
            title: title,
            symbol: symbol,
            height: actionHeight,
            tint: usesQuantity ? .ppPrimary : Color(uiColor: bridge.accentColor),
            isProcessing: loading,
            prominent: usesQuantity && quantity > 0 && !isUnavailable
        )
    }

    private var notifyAction: some View {
        Button {
            guard !notificationLoading else { return }
            notificationLoading = true
            PPUniversalCellSwiftUIBridge.registerStockNotification(
                for: viewModel
            ) { success in
                DispatchQueue.main.async {
                    notificationLoading = false
                    notificationRegistered = success
                }
            }
        } label: {
            actionLabel(
                title: PPMarketplaceText.localized(
                    notificationRegistered
                        ? "home_pulse_notify_registered"
                        : "home_pulse_notify_available"
                ),
                symbol: notificationRegistered ? "checkmark" : "bell",
                loading: notificationLoading
            )
        }
        .buttonStyle(.plain)
        .disabled(notificationLoading || notificationRegistered)
    }

    private var addToCartAction: some View {
        Button {
            mutateQuantity(1)
        } label: {
            actionLabel(
                title: PPMarketplaceText.localized("home_pulse_add_to_cart"),
                symbol: "cart.badge.plus"
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(PPMarketplaceText.localized("home_pulse_add_to_cart"))
    }

    private var quantityStepper: some View {
        HStack(spacing: PPSpace.sm) {
            quantityButton(
                symbol: quantity == 1 ? "trash" : "minus",
                accessibilityKey: "home_pulse_decrease_quantity_a11y"
            ) {
                mutateQuantity(quantity - 1)
            }

            Text(quantity.formatted(.number.locale(Locale(identifier: Language.isRTL() ? "ar" : "en"))))
                .font(HomeFont.bold(16))
                .frame(maxWidth: .infinity)
                .accessibilityLabel(
                    PPMarketplaceText.formatted(
                        "home_pulse_quantity_a11y",
                        quantity
                    )
                )

            quantityButton(
                symbol: "plus",
                accessibilityKey: "home_pulse_increase_quantity_a11y"
            ) {
                mutateQuantity(min(stockLimit, quantity + 1))
            }
            .disabled(quantity >= stockLimit)
        }
        .frame(height: actionHeight)
        .padding(.horizontal, PPSpace.xs)
        .foregroundStyle(Color.white)
        .background(
            Color.ppPrimary,
            in: RoundedRectangle(cornerRadius: 9, style: .continuous)
        )
    }

    private func quantityButton(
        symbol: String,
        accessibilityKey: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Color.white)
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(PPMarketplaceText.localized(accessibilityKey))
    }

    @ViewBuilder
    private var actionMenu: some View {
        Button {
            bridge.share(item: viewModel)
        } label: {
            Label(PPMarketplaceText.localized("Share"), systemImage: "square.and.arrow.up")
        }

        if viewModel.isOwner {
            Button {
                bridge.edit(item: viewModel)
            } label: {
                Label(PPMarketplaceText.localized("Edit"), systemImage: "pencil")
            }

            Button {
                bridge.toggleVisibility(for: viewModel)
            } label: {
                Label(
                    PPMarketplaceText.localized(
                        viewModel.isPubliclyVisible
                            ? "listing_hide_action"
                            : "listing_show_action"
                    ),
                    systemImage: viewModel.isPubliclyVisible ? "eye.slash" : "eye"
                )
            }

            Button(role: .destructive) {
                bridge.delete(item: viewModel)
            } label: {
                Label(PPMarketplaceText.localized("Delete"), systemImage: "trash")
            }
        } else {
            Button {
                bridge.chat(about: viewModel)
            } label: {
                Label(PPMarketplaceText.localized("Chat"), systemImage: "message")
            }

            Button {
                bridge.report(item: viewModel)
            } label: {
                Label(
                    PPMarketplaceText.localized("report"),
                    systemImage: "exclamationmark.bubble"
                )
            }
        }

        Button {
            bridge.toggleSaveForLater(for: viewModel)
            isSavedForLater.toggle()
        } label: {
            Label(
                PPMarketplaceText.localized(
                    isSavedForLater
                        ? "saved_for_later_remove_action"
                        : "saved_for_later_add_action"
                ),
                systemImage: isSavedForLater ? "bookmark.slash" : "bookmark"
            )
        }
    }

    private func synchronizeState() {
        refreshQuantity()
        refreshSavedForLater()
    }

    private func refreshQuantity() {
        quantity = min(
            stockLimit,
            max(0, PPUniversalCellSwiftUIBridge.cartQuantity(for: viewModel))
        )
    }

    private func refreshSavedForLater() {
        guard let modelID = viewModel.modelID, !modelID.isEmpty else {
            isSavedForLater = false
            return
        }
        isSavedForLater = PPSaveForLaterManager.shared().isItemSaved(modelID)
    }

    private func mutateQuantity(_ proposed: Int) {
        let next = min(max(0, proposed), stockLimit)
        if reduceMotion {
            quantity = next
        } else {
            withAnimation(.easeOut(duration: 0.16)) {
                quantity = next
            }
        }
        bridge.changeQuantity(for: viewModel, quantity: next)
    }

    private var mediaHeight: CGFloat {
        if usesQuantity && (layout == .pinterest || layout == .mosaic || layout == .showcase) {
            return HomeUniversalCardSizing.productMediaHeight
        }
        switch layout {
        case .focus: return dynamicTypeSize.isAccessibilitySize ? 320 : 292
        case .pinterest, .mosaic: return dynamicTypeSize.isAccessibilitySize ? 250 : 188
        case .showcase: return dynamicTypeSize.isAccessibilitySize ? 280 : 242
        case .compact: return 190
        }
    }

    private var remoteImageSize: CGSize { Self.imageSize(for: layout) }

    static func imageSize(for layout: PPMarketplaceLayout) -> CGSize {
        switch layout {
        case .compact: return CGSize(width: 300, height: 380)
        case .pinterest, .mosaic: return CGSize(width: 420, height: 460)
        case .showcase: return CGSize(width: 760, height: 520)
        case .focus: return CGSize(width: 900, height: 700)
        }
    }

    private var accessibilitySummary: String {
        [
            viewModel.title,
            viewModel.subtitle,
            viewModel.priceText,
            viewModel.availabilityText,
            quantity > 0
                ? PPMarketplaceText.formatted(
                    "home_pulse_in_cart_quantity_a11y",
                    quantity
                )
                : ""
        ]
        .filter { !$0.isEmpty }
        .joined(separator: ", ")
    }
}

@available(iOS 15.0, *)
private struct PPMarketplaceCompatibilityFavorite: UIViewRepresentable {
    let itemID: String
    let collection: String
    let isRightToLeft: Bool
    let accentColor: UIColor

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> FavoriteFloatingButton {
        let button = FavoriteFloatingButton(type: .custom)
        button.hidesBackground = true
        return button
    }

    func updateUIView(
        _ button: FavoriteFloatingButton,
        context: Context
    ) {
        button.favoriteAccentColor = accentColor
        button.semanticContentAttribute = isRightToLeft
            ? .forceRightToLeft
            : .forceLeftToRight
        let signature = "\(collection)|\(itemID)"
        guard context.coordinator.signature != signature else { return }
        context.coordinator.signature = signature
        button.adID = itemID
        button.collection = collection
        button.initValue()
    }

    final class Coordinator {
        var signature = ""
    }
}

// Compatibility path keeps AppRemoteImage's loading/error/retry UI, then
// overlays the same product canvas as the modern Universal Cell.
private struct PPMarketplaceAdaptiveProductMedia: View {
    let scope: String
    let url: String?
    let cacheKey: String?
    let size: CGSize
    let localImage: UIImage?
    let placeholder: UIImage?
    @State private var loaded: UIImage?

    var body: some View {
        if (url ?? "").isEmpty {
            PPMarketplaceAdaptiveProductBitmap(image: localImage ?? placeholder,
                                                isPlaceholder: localImage == nil)
        } else {
            AppRemoteImage(urlString: url, cacheKey: cacheKey, displaySize: size,
                           contentMode: .fit, showsRetryAction: true,
                           onImageLoaded: { loaded = $0 })
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay {
                    if let loaded, scope == AppRemoteImagePipeline.bindingScope {
                        PPMarketplaceAdaptiveProductBitmap(image: loaded, isPlaceholder: false)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .allowsHitTesting(false)
                    }
                }
        }
    }
}

private struct PPMarketplaceAdaptiveProductBitmap: UIViewRepresentable {
    let image: UIImage?
    let isPlaceholder: Bool

    func makeUIView(context: Context) -> PPUniversalAdaptiveProductImageView {
        let view = PPUniversalAdaptiveProductImageView()
        view.contentMode = .scaleAspectFit
        view.clipsToBounds = true
        view.adaptiveProductMedia = true
        return view
    }

    func updateUIView(_ view: PPUniversalAdaptiveProductImageView, context: Context) {
        view.adaptivePlaceholder = isPlaceholder ? image : nil
        view.image = image
    }
}
