import SwiftUI
import UIKit

/// The same full-media product image treatment on the iOS 15 Home renderer.
struct HomePreparedProductImage: UIViewRepresentable {
    // Rebind the existing UIKit view on sign-in/out even when the URL is unchanged.
    @ObservedObject private var imageAccount = AppFeedImageScopeObserver.shared
    let url: String?
    let placeholder: UIImage?
    var localImage: UIImage? = nil
    @Environment(\.isHomeFeedShelf) private var isHomeFeedShelf
    @Environment(\.homeVerticalScrollActive) private var homeVerticalScrollActive
    @Environment(\.homeShelfCardOrdinal) private var homeShelfCardOrdinal

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIImageView {
        let view = PPUniversalAdaptiveProductImageView()
        view.adaptiveProductMedia = true
        view.contentMode = .scaleAspectFit
        view.isAccessibilityElement = false
        view.clipsToBounds = true
        return view
    }

    func updateUIView(_ view: UIImageView, context: Context) {
        let localID = (url ?? "").isEmpty ? localImage.map { ObjectIdentifier($0) } : nil
        let scope = AppRemoteImagePipeline.bindingScope
        let shouldDefer = isHomeFeedShelf &&
            homeShelfCardOrdinal >= 4 &&
            homeVerticalScrollActive &&
            !(url ?? "").isEmpty
        let inputsChanged = !context.coordinator.loaded ||
            context.coordinator.url != url ||
            context.coordinator.localID != localID ||
            context.coordinator.scope != scope
        let shouldResumeDeferred = context.coordinator.deferredForVerticalScroll && !shouldDefer
        guard inputsChanged || shouldResumeDeferred else { return }
        if inputsChanged {
            context.coordinator.localID = localID
            context.coordinator.scope = scope
            context.coordinator.generation &+= 1
            context.coordinator.loaded = true
            context.coordinator.url = url
            context.coordinator.task?.cancel()
            context.coordinator.task = nil
        }
        let targetSize = CGSize(width: 240, height: 144)
        // A restored shelf may already show its fifth or later product.
        // Only cold work should wait for the vertical gesture to settle.
        if let url, !url.isEmpty,
           let cached = AppRemoteImagePipeline.cachedThumbnail(urlString: url, displaySize: targetSize),
           AppRemoteImagePipeline.bindingScope == scope {
            context.coordinator.deferredForVerticalScroll = false
            (view as? PPUniversalAdaptiveProductImageView)?.adaptivePlaceholder = nil
            UIView.performWithoutAnimation { view.image = cached }
            return
        }
        if inputsChanged {
            let adaptiveView = view as? PPUniversalAdaptiveProductImageView
            let resolvedPlaceholder = placeholder ?? UIImage(systemName: "shippingbox")
            adaptiveView?.adaptivePlaceholder = resolvedPlaceholder
            if (url ?? "").isEmpty, let localImage {
                adaptiveView?.adaptivePlaceholder = nil
                view.image = localImage
            } else {
                view.image = (url ?? "").isEmpty ? resolvedPlaceholder : nil
            }
            view.tintColor = .secondaryLabel
        }
        guard let url, !url.isEmpty else {
            context.coordinator.deferredForVerticalScroll = false
            return
        }
        if shouldDefer {
            context.coordinator.deferredForVerticalScroll = true
            return
        }
        context.coordinator.deferredForVerticalScroll = false
        let generation = context.coordinator.generation
        let resolvedPlaceholder = placeholder ?? UIImage(systemName: "shippingbox")
        let coordinator = context.coordinator
        coordinator.task = AppRemoteImagePipeline.load(
            urlString: url,
            cacheKey: url,
            displaySize: targetSize,
            isPrefetch: isHomeFeedShelf && homeShelfCardOrdinal >= 6
        ) { [weak view, weak coordinator] image in
            guard coordinator?.url == url, coordinator?.generation == generation,
                  coordinator?.scope == scope, AppRemoteImagePipeline.bindingScope == scope else { return }
            coordinator?.task = nil
            guard let image else {
                view?.image = resolvedPlaceholder
                return
            }
            (view as? PPUniversalAdaptiveProductImageView)?.adaptivePlaceholder = nil
            UIView.performWithoutAnimation {
                view?.image = image
                // If the canvas has not been sized, its normal layout pass
                // owns the first render. Do not force zero-bounds layout.
                if let view, !view.bounds.isEmpty {
                    view.setNeedsLayout()
                    view.layoutIfNeeded()
                }
            }
        }
    }

    static func dismantleUIView(_ view: UIImageView, coordinator: Coordinator) {
        coordinator.generation &+= 1
        coordinator.url = nil
        coordinator.deferredForVerticalScroll = false
        coordinator.task?.cancel()
    }

    final class Coordinator {
        var loaded = false
        var deferredForVerticalScroll = false
        var generation: UInt = 0
        var url: String?
        var localID: ObjectIdentifier?
        var scope: String?
        var task: AppRemoteImageTask?
    }
}

private struct HomeProductInformationHeightEnvironmentKey: EnvironmentKey {
    static let defaultValue: CGFloat? = nil
}

enum HomeProductInformationRegion: Hashable {
    case identity
    case metadata
    case commerceBody
}

struct HomeProductInformationRegionsKey: PreferenceKey, EnvironmentKey {
    static let defaultValue: [HomeProductInformationRegion: CGFloat] = [:]

    static func reduce(value: inout Value, nextValue: () -> Value) {
        value.merge(nextValue(), uniquingKeysWith: max)
    }
}

/// Display facts for one immutable Home snapshot. Never use family totals
/// as a cart ceiling, or infer category membership from a product name.
struct HomeProductFacts {
    let id: String
    let compatibility: String?
    let measurement: String?
    let measurementSymbol: String?
    let family: PPUniversalAvailability?

    init?(card: HomeCardModel, categoryID: Int?, categoryName: String?, categoryTitle: String?) {
        let model = card.viewModel
        guard let item = model.modelObject as? PetAccessory else { return nil }
        id = card.id
        var ids = Set((item.petMainCategoryIDs ?? []).map(\.intValue).filter { $0 > 0 })
        if item.petMainCategoryID > 0 { ids.insert(item.petMainCategoryID) }
        if let categoryID, let categoryName, let categoryTitle, !categoryTitle.isEmpty,
           !item.isAllCategories, ids.count > 1, ids.contains(categoryID),
           !model.title.localizedCaseInsensitiveContains(categoryTitle) {
            compatibility = String(format: HomeModelAdapter.localized(
                "home_also_suitable", fallback: "Also suitable for %@"), categoryName)
        } else {
            compatibility = nil
        }
        let size = Self.clean(PPAccessoryViewerLegacyBridge.sizeText(for: item)).map { value in
            // Distinguish a numbered size from a weight without guessing units.
            value.allSatisfy { $0.isNumber }
                ? String(format: HomeModelAdapter.localized("home_numbered_size", fallback: "Size %@"), value)
                : value
        }
        let weightLabel = Self.clean(PPAccessoryViewerLegacyBridge.weightText(for: item))
        let values = [size, weightLabel].compactMap { $0 }.map(HomeModelAdapter.isolated)
        measurement = values.isEmpty ? nil : values.joined(separator: " • ")
        measurementSymbol = values.isEmpty ? nil : (size == nil ? "scalemass.fill" : "ruler.fill")

        if PPUniversalCellSwiftUIBridge.requiresVariantSelection(for: model) {
            // Older catalog entries can omit both aggregate fields. In that
            // case only the picker can establish which options can be bought.
            let aggregate = item.hasInStockVariants || item.totalAvailableStock > 0
            let active = !item.isBlocked && !item.isDeleted && !item.isDisabled
            // A global family total cannot prove stock at a specific branch.
            let available = active && (item.isPurchasable ||
                (Self.clean(item.storeBranchId) == nil && aggregate))
            let label = available
                ? HomeModelAdapter.localized("home_options_available", fallback: "Options available")
                : HomeModelAdapter.localized("home_check_options", fallback: "Check availability")
            family = PPUniversalAvailability(text: label, tone: available ? .available : .neutral)
        } else {
            family = nil
        }
    }

    private static func clean(_ input: String?) -> String? {
        let text = input?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return text.isEmpty ? nil : text
    }
}

private struct HomeProductFactsKey: EnvironmentKey {
    static let defaultValue: HomeProductFacts? = nil
}

extension EnvironmentValues {
    var homeProductFacts: HomeProductFacts? {
        get { self[HomeProductFactsKey.self] }
        set { self[HomeProductFactsKey.self] = newValue }
    }
}

private struct HomeFeedShelfKey: EnvironmentKey {
    static let defaultValue = false
}

private struct HomeShelfCardOrdinalKey: EnvironmentKey {
    static let defaultValue = 0
}

private struct HomeDiscoverServicesShelfKey: EnvironmentKey {
    static let defaultValue = false
}

// The shelf owns the card's width. Do not infer service media width from
// transient height proposals or the intrinsic size of downloaded artwork.
private struct HomeDiscoverServiceCardWidthKey: EnvironmentKey {
    static let defaultValue: CGFloat? = nil
}

extension EnvironmentValues {
    var homeDiscoverServiceCardWidth: CGFloat? {
        get { self[HomeDiscoverServiceCardWidthKey.self] }
        set { self[HomeDiscoverServiceCardWidthKey.self] = newValue }
    }

    var isHomeDiscoverServicesShelf: Bool {
        get { self[HomeDiscoverServicesShelfKey.self] }
        set { self[HomeDiscoverServicesShelfKey.self] = newValue }
    }

    /// Some related-product screens also use the compact universal card.
    /// Only the main Home feed lays out an intrinsic, open shelf.
    var isHomeFeedShelf: Bool {
        get { self[HomeFeedShelfKey.self] }
        set { self[HomeFeedShelfKey.self] = newValue }
    }

    var homeShelfCardOrdinal: Int {
        get { self[HomeShelfCardOrdinalKey.self] }
        set { self[HomeShelfCardOrdinalKey.self] = newValue }
    }

    var homeProductInformationHeight: CGFloat? {
        get { self[HomeProductInformationHeightEnvironmentKey.self] }
        set { self[HomeProductInformationHeightEnvironmentKey.self] = newValue }
    }

    var homeProductInformationRegions: [HomeProductInformationRegion: CGFloat] {
        get { self[HomeProductInformationRegionsKey.self] }
        set { self[HomeProductInformationRegionsKey.self] = newValue }
    }
}

struct HomeProductInformationHeightPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

extension View {
    @ViewBuilder
    func homeDiscoverServiceMediaFrame(fullWidth: Bool, cardWidth: CGFloat?, defaultHeight: CGFloat) -> some View {
        // Account for the existing 3pt outer card padding and the new
        // service-only media inset exactly once in both Home renderers.
        let totalHorizontalInset = 2 * (3 + PPUniversalCardMetrics.serviceMediaHorizontalInset)
        if fullWidth, let cardWidth, cardWidth.isFinite, cardWidth > totalHorizontalInset {
            let mediaWidth = cardWidth - totalHorizontalInset
            self.frame(width: mediaWidth,
                       height: mediaWidth / HomeUniversalCardSizing.discoverServiceMediaAspectRatio)
        } else if fullWidth {
            // Standalone/unmeasured previews must not shrink width to fit height.
            self.frame(maxWidth: .infinity)
                .frame(height: defaultHeight)
        } else {
            self.frame(height: defaultHeight)
        }
    }

    func homeProductInformationRegion(_ region: HomeProductInformationRegion, enabled: Bool,
                                      mediaCredit: CGFloat = 0, alignment: Alignment = .topLeading,
                                      onMeasure: ((CGFloat) -> Void)? = nil) -> some View {
        modifier(HomeProductInformationRegionModifier(
            region: region, enabled: enabled, mediaCredit: mediaCredit,
            alignment: alignment, onMeasure: onMeasure
        ))
    }

    @ViewBuilder
    func homeProductInformationMeasurement(enabled: Bool) -> some View {
        if enabled {
            self
                .background {
                    GeometryReader { geometry in
                        Color.clear.preference(
                            key: HomeProductInformationHeightPreferenceKey.self,
                            value: geometry.size.height
                        )
                    }
                }
        } else {
            self
        }
    }
}

/// Measure the natural content before applying the rail's shared height. This
/// aligns the metadata and action baselines without a Spacer or a feedback loop
/// that could inflate the card on each layout pass.
private struct HomeProductInformationRegionModifier: ViewModifier {
    let region: HomeProductInformationRegion
    let enabled: Bool
    let mediaCredit: CGFloat
    let alignment: Alignment
    let onMeasure: ((CGFloat) -> Void)?
    @Environment(\.homeProductInformationRegions) private var heights

    @ViewBuilder
    func body(content: Content) -> some View {
        if enabled {
            content
                .fixedSize(horizontal: false, vertical: true)
                .background {
                    GeometryReader { geometry in
                        Color.clear.preference(
                            key: HomeProductInformationRegionsKey.self,
                            value: [region: geometry.size.height]
                        )
                    }
                }
                .onPreferenceChange(HomeProductInformationRegionsKey.self) { values in
                    if let height = values[region], height.isFinite, height > 0 {
                        onMeasure?(ceil(height))
                    }
                }
                .frame(minHeight: heights[region].map { max(0, $0 - mediaCredit) }, alignment: alignment)
        } else {
            content
        }
    }
}

/// Move unused space from the complete information block into the photo.
/// A missing fact row can save more height than a shorter title. Limit growth
/// to half the original photo height when a neighbor has unusually long text.
enum HomeProductMediaCredit {
    static func resolve(body: CGFloat?, ownBody: CGFloat, mediaHeight: CGFloat) -> CGFloat {
        guard let body, body.isFinite, ownBody.isFinite, ownBody > 0, body > ownBody,
              mediaHeight.isFinite, mediaHeight > 0 else { return 0 }
        return min(body - ownBody, floor(mediaHeight / 2))
    }
}

/// Loaded product rails share the tallest intrinsic information stack.
struct HomeUniversalCardSizing: DynamicProperty {
    static let productMediaHeight: CGFloat = 134
    static let advertisementMediaHeight: CGFloat = 134
    static let serviceMediaHeight: CGFloat = 116
    static let discoverServiceMediaAspectRatio: CGFloat = 4.0 / 3.0
    // Renderer inset (3), card inset (6), compact information padding (8).
    private static let productInformationInsets: CGFloat = 16

    @Environment(\.homeProductInformationHeight) private var measuredInformationHeight
    @ScaledMetric(relativeTo: .body) private var productInformationHeight: CGFloat = 142
    @ScaledMetric(relativeTo: .body) private var advertisementInformationHeight: CGFloat = 110
    @ScaledMetric(relativeTo: .body) private var serviceInformationHeight: CGFloat = 208

    func height(isAdvertisement: Bool, isService: Bool = false, measuredProductInformationHeight: CGFloat? = nil) -> CGFloat {
        if isService {
            return Self.serviceMediaHeight + serviceInformationHeight + Self.productInformationInsets
        }
        if isAdvertisement {
            return Self.advertisementMediaHeight + advertisementInformationHeight
        }
        let candidate = measuredProductInformationHeight ?? measuredInformationHeight
        let measured = candidate.flatMap { $0 > 0 ? $0 : nil }
        let informationHeight = measured.map { ceil($0) + Self.productInformationInsets }
            ?? productInformationHeight
        return Self.productMediaHeight + informationHeight
    }
}

struct HomeUniversalCard: View {
    let card: HomeCardModel
    let delegate: PPUniversalCellDelegate?
    let onTap: () -> Void
    let onQuantityChange: (Int) -> Void
    let entrancePresented: Bool
    let entranceOrdinal: Int

    init(
        card: HomeCardModel,
        delegate: PPUniversalCellDelegate?,
        onTap: @escaping () -> Void,
        onQuantityChange: @escaping (Int) -> Void,
        entrancePresented: Bool,
        entranceOrdinal: Int
    ) {
        self.card = card
        self.delegate = delegate
        self.onTap = onTap
        self.onQuantityChange = onQuantityChange
        self.entrancePresented = entrancePresented
        self.entranceOrdinal = entranceOrdinal
    }

    var body: some View {
        Group {
            if #available(iOS 16.0, *) {
                HomeUniversalDirectCard(
                    card: card,
                    delegate: delegate,
                    onQuantityChange: onQuantityChange
                )
            } else {
                HomeUniversalCompatibilityCard(
                    card: card,
                    onTap: onTap,
                    onQuantityChange: onQuantityChange
                )
            }
        }
        .environment(\.isHomeFeedShelf, true)
        .environment(\.homeShelfCardOrdinal, entranceOrdinal)
        .environment(\.homeProductFacts, card.productFacts)
        .frame(maxWidth: .infinity)
        .fixedSize(horizontal: false, vertical: true)
        .homeHorizontalCellReveal(
            ordinal: entranceOrdinal,
            entranceAlreadyPlayed: entrancePresented
        )
    }
}

@available(iOS 16.0, *)
private struct HomeUniversalDirectCard: View {
    let card: HomeCardModel
    let delegate: PPUniversalCellDelegate?
    let onQuantityChange: (Int) -> Void

    var body: some View {
        PPUniversalCardView(
            viewModel: card.viewModel,
            delegate: delegate,
            context: card.context,
            layoutMode: .cellLayoutModeVertical,
            discountMode: .badge,
            imageLoader: nil,
            showsSubtitle: true,
            isHomePresentation: true,
            borderMode: .pordersForHomeView,
            onTap: nil,
            onQuantityChange: onQuantityChange
        )
        // Home owns row/cell appearance. A settled shelf context keeps the
        // reusable service card from adding its separate entrance underneath.
        .ppUniversalHomeShelfEntrance(isPresented: true, ordinal: 0)
    }
}

private struct HomeUniversalCompatibilityCard: View {
    @Environment(\.isHomeDiscoverServicesShelf) private var isHomeDiscoverServicesShelf
    @Environment(\.homeDiscoverServiceCardWidth) private var homeDiscoverServiceCardWidth
    let card: HomeCardModel
    let onTap: () -> Void
    let onQuantityChange: (Int) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @AppStorage("PPShowProductProviders") private var showProductProviders = false
    @AppStorage("PPUserShowProductProviders") private var userShowProductProviders = true
    @ScaledMetric(relativeTo: .headline) private var titleMinimumHeight: CGFloat = 26

    @Environment(\.homeProductInformationRegions) private var informationRegions
    @State private var measuredBodyHeight: CGFloat = 0

    private var mediaCredit: CGFloat {
        guard usesProductMedia, !dynamicTypeSize.isAccessibilitySize else { return 0 }
        return HomeProductMediaCredit.resolve(
            body: informationRegions[.commerceBody],
            ownBody: measuredBodyHeight,
            mediaHeight: HomeUniversalCardSizing.productMediaHeight
        )
    }

    @State private var quantity = 0
    @State private var notificationLoading = false
    @State private var notificationRegistered = false

    private var viewModel: PPUniversalCellViewModel {
        card.viewModel
    }

    private var usesQuantity: Bool {
        PPUniversalCellSwiftUIBridge.usesQuantityControl(for: viewModel)
    }

    private var usesProductMedia: Bool {
        switch card.kind {
        case .accessory, .food, .medicine, .buyAgain: return true
        case .advertisement, .service: return false
        }
    }

    private var measurementText: String? {
        guard usesProductMedia, viewModel.modelObject is PetAccessory else { return nil }
        if let facts = card.productFacts { return facts.measurement }
        return PPUniversalCellSwiftUIBridge.metadataText(for: viewModel)
    }

    private var measurementSymbol: String? {
        if let facts = card.productFacts { return facts.measurementSymbol }
        return PPUniversalCellSwiftUIBridge.metadataSystemImage(for: viewModel)
    }

    private var showsMediaMeasurement: Bool {
        PPUniversalMediaMeasurement.canOverlay(
            text: measurementText, symbol: measurementSymbol,
            dynamicTypeSize: dynamicTypeSize, compact: false,
            hasCompetingNotices: !viewModel.badgeText.isEmpty,
            hasVideo: viewModel.isVideoMedia
        )
    }

    private var availabilityLabel: String {
        card.productFacts?.family?.text ?? viewModel.availabilityText
    }

    private var stockLimit: Int {
        max(0, PPUniversalCellSwiftUIBridge.stockLimit(for: viewModel))
    }

    private var isUnavailable: Bool {
        usesQuantity && stockLimit == 0
    }

    private var isAdvertisement: Bool {
        card.kind == .advertisement || card.context == .forAds || card.context == .forHomeAds
    }

    private var requiresVariantSelection: Bool {
        PPUniversalCellSwiftUIBridge.requiresVariantSelection(for: viewModel)
    }

    private var isServiceMedia: Bool {
        card.kind == .service || card.context == .forServices
    }

    private var fullWidthServiceMedia: Bool {
        isHomeDiscoverServicesShelf && isServiceMedia
    }

    private var mediaCornerRadius: CGFloat {
        isServiceMedia ? PPUniversalCardMetrics.serviceMediaCornerRadius : PPUniversalCardMetrics.mediaCornerRadius
    }

    private var mediaHeight: CGFloat {
        isAdvertisement
            ? HomeUniversalCardSizing.advertisementMediaHeight
            : HomeUniversalCardSizing.productMediaHeight + mediaCredit
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.ppSecondarySurface
                .overlay(alignment: .center) {
                    Group {
                        if usesProductMedia {
                            GeometryReader { canvas in
                                HomePreparedProductImage(url: viewModel.imageURL, placeholder: viewModel.placeholder, localImage: viewModel.image)
                                    .frame(width: canvas.size.width, height: canvas.size.height)
                                    .clipped()
                            }
                        } else {
                            HomeRemoteImage(
                                urlString: viewModel.imageURL,
                                placeholder: viewModel.image ?? viewModel.placeholder,
                                contentMode: (fullWidthServiceMedia || isAdvertisement) ? .scaleAspectFill : .scaleAspectFit,
                                cacheKey: card.id,
                                displaySize: CGSize(width: 240, height: mediaHeight)
                            )
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    .padding(usesProductMedia || fullWidthServiceMedia || isAdvertisement ? 0 : 6)
                }
                .frame(maxWidth: .infinity)
                .homeDiscoverServiceMediaFrame(fullWidth: fullWidthServiceMedia,
                                               cardWidth: homeDiscoverServiceCardWidth,
                                               defaultHeight: mediaHeight)
                .clipShape(PPUniversalMediaRoundedShape(topRadius: mediaCornerRadius, bottomRadius: mediaCornerRadius))
                .overlay(alignment: .topTrailing) {
                    if !viewModel.badgeText.isEmpty {
                        Text(viewModel.badgeText)
                            .font(HomeFont.bold(10))
                            .foregroundStyle(Color.ppTextPrimary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.ppSurfaceRaised, in: Capsule())
                            .padding(6)
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    if showsMediaMeasurement, let text = measurementText, let symbol = measurementSymbol {
                        PPUniversalMediaMeasurementBadge(text: text, symbol: symbol)
                            .padding(6)
                    }
                }
            .padding(.horizontal, isServiceMedia ? PPUniversalCardMetrics.serviceMediaHorizontalInset : 0)
            .contentShape(Rectangle())
            .onTapGesture(perform: onTap)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(viewModel.title)
                            .font(.custom("Beiruti-Bold", size: 15, relativeTo: .headline))
                            .foregroundStyle(Color.ppTextPrimary)
                            .multilineTextAlignment(.leading)
                            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : (fullWidthServiceMedia ? 1 : 3))
                            .truncationMode(.tail)
                            .frame(maxWidth: .infinity, minHeight: isAdvertisement ? titleMinimumHeight : nil, alignment: .topLeading)

                        let adSubtitle: String = {
                            if isAdvertisement {
                                let loc = viewModel.location.trimmingCharacters(in: .whitespacesAndNewlines)
                                return !loc.isEmpty ? loc : HomeModelAdapter.localized("ad_no_location_placeholder", fallback: "Location not specified")
                            }
                            return viewModel.subtitle
                        }()

                        if !adSubtitle.isEmpty {
                            if isAdvertisement {
                                let loc = viewModel.location.trimmingCharacters(in: .whitespacesAndNewlines)
                                let isPlaceholder = loc.isEmpty
                                HStack(spacing: 4) {
                                    Image(systemName: isPlaceholder ? "mappin.slash" : "mappin.and.ellipse")
                                        .font(.system(size: 10.5, weight: .bold))
                                        .foregroundColor(isPlaceholder ? Color.ppTextSecondary : .ppPrimary)
                                    Text(isPlaceholder
                                        ? adSubtitle
                                        : "\(HomeModelAdapter.localized("location", fallback: "Location")): \(adSubtitle)")
                                        .font(HomeFont.caption1())
                                        .foregroundStyle(isPlaceholder ? Color.ppTextSecondary : Color.ppTextPrimary)
                                        .lineLimit(1)
                                }
                            } else {
                                Text(adSubtitle)
                                    .font(HomeFont.caption1())
                                    .foregroundStyle(Color.ppTextSecondary)
                                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                            }
                        }

                        availability

                        let showsInlineStockBadge = !isAdvertisement && !availabilityLabel.isEmpty
                        let stockTone = card.productFacts?.family?.tone ?? PPUniversalStockAvailabilityBadge.tone(
                            from: PPUniversalCellSwiftUIBridge.availabilityTone(for: viewModel, context: card.context)
                        )
                        Group {
                            if showsInlineStockBadge {
                                VStack(alignment: .leading, spacing: 2) {
                                    if dynamicTypeSize.isAccessibilitySize {
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(viewModel.priceText)
                                                .font(.custom("Beiruti-Bold", size: 22, relativeTo: .title2))
                                                .foregroundStyle(Color.ppTextPrimary)
                                                .fixedSize(horizontal: false, vertical: true)
                                            PPUniversalStockAvailabilityBadge(
                                                text: availabilityLabel,
                                                tone: stockTone,
                                                compact: true,
                                                singleLine: false
                                            )
                                        }
                                    } else {
                                        HStack(alignment: .center, spacing: 6) {
                                            Text(viewModel.priceText)
                                                .font(.custom("Beiruti-Bold", size: 22, relativeTo: .title2))
                                                .foregroundStyle(Color.ppTextPrimary)
                                                .lineLimit(1)
                                                .fixedSize(horizontal: true, vertical: false)
                                            Spacer(minLength: 4)
                                            PPUniversalStockAvailabilityBadge(
                                                text: availabilityLabel,
                                                tone: stockTone,
                                                compact: true,
                                                singleLine: true
                                            )
                                        }
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                    if viewModel.hasOffer, !viewModel.discountText.isEmpty {
                                        PPDiscountBadge(localizedText: viewModel.discountText, style: .inline)
                                    }
                                }
                                .padding(.top, 5)
                                .overlay(alignment: .top) {
                                    PPUniversalFadedHairline(tint: Color.ppSeparator)
                                }
                            } else {
                                HStack(alignment: .firstTextBaseline, spacing: PPSpace.xs) {
                                    Text(viewModel.priceText)
                                        .font(.custom("Beiruti-Bold", size: 23, relativeTo: .title2))
                                        .foregroundStyle(Color.ppTextPrimary)
                                        .fixedSize(horizontal: false, vertical: true)

                                    if viewModel.hasOffer, !viewModel.discountText.isEmpty {
                                        PPDiscountBadge(localizedText: viewModel.discountText, style: .inline)
                                    }
                                }
                            }
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: onTap)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(accessibilitySummary)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction {
                        onTap()
                    }
                }
                .homeProductInformationRegion(.commerceBody, enabled: !isAdvertisement && card.kind != .service && card.context != .forServices,
                                              mediaCredit: mediaCredit, alignment: .bottomLeading,
                                              onMeasure: { if measuredBodyHeight != $0 { measuredBodyHeight = $0 } })
                if !isAdvertisement && !(showProductProviders && userShowProductProviders) {
                    action
                        .frame(maxWidth: .infinity)
                        .padding(.top, 7)
                        .overlay(alignment: .top) {
                            PPUniversalFadedHairline(tint: Color.ppSeparator)
                        }
                } else {
                    action
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, PPSpace.xs)
            .padding(.top, PPSpace.sm)
            .padding(.bottom, PPSpace.xs)
        }
        .padding(3)
        .background {
            ZStack {
                RoundedRectangle(cornerRadius: HomeVisualTokens.universalCardCorner, style: .continuous)
                    .fill(Color.ppForeground)
                Button(action: onTap) {
                    RoundedRectangle(cornerRadius: HomeVisualTokens.universalCardCorner, style: .continuous)
                        .fill(Color.clear)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHidden(true)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: HomeVisualTokens.universalCardCorner, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: HomeVisualTokens.universalCardCorner, style: .continuous)
                .strokeBorder(
                    HomeVisualTokens.cardBorder(colorScheme: colorScheme, contrast: contrast),
                    lineWidth: HomeVisualTokens.cardBorderWidth(contrast: contrast)
                )
                .allowsHitTesting(false)
        }
        .accessibilityElement(children: .contain)
        .onAppear(perform: refreshQuantity)
        .onReceive(
            NotificationCenter.default.publisher(for: Notification.Name("CartUpdated"))
        ) { _ in
            refreshQuantity()
        }
    }

    private var availability: some View {
        VStack(alignment: .leading, spacing: 2) {
            if isAdvertisement, !viewModel.availabilityText.isEmpty {
                Text(viewModel.availabilityText)
            }
            if let compatibility = card.productFacts?.compatibility {
                PPUniversalDiscoveryFact(text: compatibility, symbol: "pawprint")
            }
            if let variantInfo = viewModel.variantInfoText, !variantInfo.isEmpty {
                PPUniversalDiscoveryFact(
                    text: variantInfo,
                    symbol: viewModel.variantInfoIconName ?? "square.2.layers.3d"
                )
            }
            if !showsMediaMeasurement, let text = measurementText, !text.isEmpty {
                if let symbol = measurementSymbol {
                    Label(text, systemImage: symbol)
                } else {
                    Text(text)
                }
            }
        }
        .font(HomeFont.caption1())
        .foregroundStyle(usesProductMedia && contrast == .increased ? Color.ppTextPrimary : .ppTextSecondary)
        .fixedSize(horizontal: false, vertical: true)
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
        .accessibilityElement(children: .combine)
    }

    private var actionHeight: CGFloat {
        PPProductCardActionMetrics.height(for: dynamicTypeSize)
    }

    private func actionLabel(title: String, symbol: String, loading: Bool = false) -> some View {
        PPProductCardActionLabel(
            title: title, symbol: symbol, height: actionHeight,
            tint: usesQuantity ? .ppPrimary : .ppTextPrimary,
            isProcessing: loading,
            prominent: usesQuantity && quantity > 0 && !isUnavailable && card.kind != .service && card.context != .forServices
        )
    }

    @ViewBuilder
    private var action: some View {
        if requiresVariantSelection {
            // The iOS 15 compatibility card routes to the existing detail flow
            // rather than ever committing the displayed family's default item.
            Button(action: onTap) {
                actionLabel(
                    title: PPAccessoryViewerL10n.text("accessory_view_options_title"),
                    symbol: "square.stack.3d.up"
                )
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.ppTextPrimary)
            .accessibilityLabel(PPAccessoryViewerL10n.text("accessory_view_options_title"))
        } else if usesQuantity {
            if isUnavailable {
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
                        title: notificationRegistered
                            ? HomeModelAdapter.localized("home_pulse_notify_registered", fallback: "You will be notified")
                            : HomeModelAdapter.localized("home_pulse_notify_available", fallback: "Notify me"),
                        symbol: notificationRegistered ? "checkmark" : "bell",
                        loading: notificationLoading
                    )
                }
                .accessibilityLabel(
                    notificationRegistered
                        ? HomeModelAdapter.localized("home_pulse_notify_registered", fallback: "You will be notified")
                        : HomeModelAdapter.localized("home_pulse_notify_available", fallback: "Notify me")
                )
                .buttonStyle(.plain)
                .disabled(notificationLoading || notificationRegistered)
            } else if quantity > 0 {
                HStack(spacing: PPSpace.xs) {
                    quantityButton(
                        symbol: "minus",
                        labelKey: "home_pulse_decrease_quantity_a11y",
                        fallback: "Decrease quantity"
                    ) {
                        mutateQuantity(quantity - 1)
                    }
                    Text(quantity.formatted(.number.locale(Locale(identifier: Language.isRTL() ? "ar" : "en"))))
                        .font(HomeFont.bold(14))
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel(
                            String(
                                format: HomeModelAdapter.localized(
                                    "home_pulse_quantity_a11y",
                                    fallback: "Quantity %d"
                                ),
                                quantity
                            )
                        )
                    quantityButton(
                        symbol: "plus",
                        labelKey: "home_pulse_increase_quantity_a11y",
                        fallback: "Increase quantity"
                    ) {
                        mutateQuantity(min(stockLimit, quantity + 1))
                    }
                    .disabled(quantity >= stockLimit)
                }
                .frame(height: actionHeight)
                .padding(.horizontal, PPSpace.xs)
                .foregroundStyle(Color.white)
                .background(Color.ppPrimary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            } else {
                Button {
                    mutateQuantity(1)
                } label: {
                    actionLabel(
                        title: HomeModelAdapter.localized("home_pulse_add_to_cart", fallback: "Add to cart"),
                        symbol: "cart.badge.plus"
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(HomeModelAdapter.localized("home_pulse_add_to_cart", fallback: "Add to cart"))
            }
        } else if !isAdvertisement {
            Button(action: onTap) {
                actionLabel(
                    title: HomeModelAdapter.localized("home_pulse_details", fallback: "Details"),
                    symbol: "arrow.forward"
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(HomeModelAdapter.localized("home_pulse_details", fallback: "Details"))
        }
    }

    private func quantityButton(
        symbol: String,
        labelKey: String,
        fallback: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .bold))
                .frame(width: actionHeight, height: actionHeight)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            HomeModelAdapter.localized(labelKey, fallback: fallback)
        )
    }

    private func mutateQuantity(_ next: Int) {
        let clamped = min(max(0, next), stockLimit)
        quantity = clamped
        onQuantityChange(clamped)
    }

    private func refreshQuantity() {
        quantity = min(
            stockLimit,
            max(
                0,
                PPUniversalCellSwiftUIBridge.cartQuantity(for: viewModel)
            )
        )
    }

    private var accessibilitySummary: String {
        let facts = card.productFacts
        let details: [String] = [
            viewModel.title,
            viewModel.priceText,
            facts?.measurement ?? (showsMediaMeasurement ? (measurementText ?? "") : ""),
            facts?.compatibility ?? "",
            facts != nil ? (viewModel.variantInfoText ?? "") : "",
            availabilityLabel,
            quantity > 0
                ? String(
                    format: HomeModelAdapter.localized(
                        "home_pulse_in_cart_quantity_a11y",
                        fallback: "In cart, quantity %d"
                    ),
                    quantity
                )
                : "",
        ]
        return details.filter { !$0.isEmpty }
        .joined(separator: ", ")
    }
}
