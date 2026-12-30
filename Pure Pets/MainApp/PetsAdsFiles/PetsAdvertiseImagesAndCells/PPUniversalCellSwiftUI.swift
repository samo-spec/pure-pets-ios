//
//  PPUniversalCellSwiftUI.swift
//  Pure Pets
//
//  SwiftUI presentation for the shared marketplace card. UIKit remains the
//  navigation and business-logic coordinator through PPUniversalCellDelegate.
//

import AVKit
import FirebaseAuth
import FirebaseFirestore
import SwiftUI
import UIKit

/// Shared visual geometry for consumer cards, including Home and UIKit hosts.
enum PPUniversalCardMetrics {
    static let cornerRadius: CGFloat = 18
    static let mediaCornerRadius: CGFloat = 10
    static let identityMediaCornerRadius: CGFloat = PPCorner.small
    // Service-only media geometry. The image and its canvas share one shape.
    static let serviceMediaCornerRadius: CGFloat = PPCorner.small
    static let serviceMediaHorizontalInset: CGFloat = PPSpace.sm
    static let productProviderMediaHorizontalInset: CGFloat = PPSpace.sm / 2
    static let actionCornerRadius: CGFloat = 14
    static let actionKeyCornerRadius: CGFloat = 12
    static let utilityCornerRadius: CGFloat = 10
    static let utilityCornerInset: CGFloat = 5
    static let utilityVisualSize: CGFloat = 32
    static let minimumTouchTarget: CGFloat = 44
}

/// Quiet, opaque backing for image controls; the hit target remains 44pt.
@available(iOS 15.0, *)
struct PPUniversalCardUtilitySurface: View {
    var selected = false
    var tint: Color = .ppPrimary
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: PPUniversalCardMetrics.utilityCornerRadius, style: .continuous)
        shape
            .fill(Color.ppSurfaceRaised)
            .overlay {
                if selected { shape.fill(tint.opacity(0.10)) }
            }
            .overlay {
                shape.strokeBorder(
                    contrast == .increased ? Color.ppTextPrimary :
                        (selected ? tint.opacity(0.45) : Color.ppSeparator.opacity(0.55)),
                    lineWidth: contrast == .increased ? 1.5 : 0.75
                )
            }
            .frame(width: PPUniversalCardMetrics.utilityVisualSize, height: PPUniversalCardMetrics.utilityVisualSize)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Shared product measurement treatment, including the iOS 15 compatibility
/// cards. Keep long values and large text in the information area instead of
/// forcing a tiny, truncated label onto the photograph.
@available(iOS 15.0, *)
enum PPUniversalMediaMeasurement {
    static func canOverlay(
        text: String?,
        symbol: String?,
        dynamicTypeSize: DynamicTypeSize,
        compact: Bool,
        hasCompetingNotices: Bool,
        hasVideo: Bool
    ) -> Bool {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty, !text.contains("\n"),
              symbol == "ruler.fill" || symbol == "scalemass.fill",
              dynamicTypeSize <= .xxLarge, !hasVideo else { return false }
        // Short horizontal media has less room; prefer the body if its
        // existing badges or a longer value would compete with the image.
        return compact ? (!hasCompetingNotices && text.count <= 12) : text.count <= 24
    }
}

@available(iOS 15.0, *)
struct PPUniversalMediaMeasurementBadge: View {
    let text: String
    let symbol: String
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .semibold))
                .accessibilityHidden(true)
            Text(text)
                .font(.custom("Beiruti-Bold", size: 12, relativeTo: .caption))
                .lineLimit(2)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Color.ppTextPrimary)
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(Color.ppSurfaceRaised, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(contrast == .increased ? Color.ppTextPrimary : Color.ppSeparator,
                              lineWidth: contrast == .increased ? 1.5 : 0.75)
                .allowsHitTesting(false)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(text)
        .allowsHitTesting(false)
    }
}

/// Compact metadata shared by the current and iOS 15 Home renderers.
@available(iOS 15.0, *)
struct PPUniversalDiscoveryFact: View {
    let text: String
    let symbol: String
    var iconColor: Color = .ppTextTertiary
    var compact = true
    var maximumLines = 2
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Image(systemName: symbol)
                .font(.system(size: compact ? 10.5 : 11, weight: .semibold))
                .foregroundStyle(iconColor)
                .accessibilityHidden(true)
            Text(text)
                .font(.custom("Beiruti-Medium", size: compact ? 11.5 : 13, relativeTo: .footnote))
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : maximumLines)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// AXIOM OMEGA Direction F — Cohesive Value Bar stock availability badge.
/// Uses the same 7pt continuous squircle dialect as PPUniversalMediaMeasurementBadge,
/// distinct semantic symbols (never color-only), and verified >= 6.3:1 ink/wash contrast
/// across Light, Dark and Increased Contrast modes.
@available(iOS 15.0, *)
struct PPUniversalStockAvailabilityBadge: View {
    let text: String
    let tone: PPUniversalAvailability.Tone
    var compact: Bool = false
    var singleLine: Bool = true
    var semanticAccent: Color = .ppPrimary
    var symbolOverride: String? = nil

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    static func tone(from objcTone: PPUniversalAvailabilityTone) -> PPUniversalAvailability.Tone {
        switch objcTone.rawValue {
        case 1: return .available
        case 2: return .limited
        case 3: return .unavailable
        case 4: return .used
        default: return .neutral
        }
    }

    static func symbol(for tone: PPUniversalAvailability.Tone) -> String {
        switch tone {
        case .available: return "checkmark.circle.fill"
        case .limited: return "clock.fill"
        case .unavailable: return "minus.circle.fill"
        case .used: return "tag.fill"
        case .neutral: return "info.circle"
        }
    }

    private var resolvedSymbol: String {
        symbolOverride ?? Self.symbol(for: tone)
    }

    private var foregroundColor: Color {
        if contrast == .increased {
            return .ppTextPrimary
        }
        switch tone {
        case .available:
            return .ppSuccess
        case .limited:
            return .ppWarning
        case .unavailable:
            return .ppError
        case .used:
            return semanticAccent
        case .neutral:
            return .ppTextSecondary
        }
    }

    private var backgroundColor: Color {
        switch tone {
        case .available:
            return Color.ppSuccess.opacity(colorScheme == .dark ? 0.16 : 0.09)
        case .limited:
            return Color.ppWarning.opacity(colorScheme == .dark ? 0.16 : 0.09)
        case .unavailable:
            return Color.ppError.opacity(colorScheme == .dark ? 0.16 : 0.09)
        case .used:
            return semanticAccent.opacity(colorScheme == .dark ? 0.16 : 0.09)
        case .neutral:
            return Color.ppSecondarySurface
        }
    }

    private var borderColor: Color {
        if contrast == .increased {
            return .ppTextPrimary
        }
        return foregroundColor.opacity(colorScheme == .dark ? 0.24 : 0.16)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        HStack(alignment: .center, spacing: 3.5) {
            if tone != .neutral {
                Image(systemName: resolvedSymbol)
                    .font(.system(size: compact ? 9.5 : 10, weight: .semibold))
                    .accessibilityHidden(true)
            }
            Text(text)
                .font(.custom("Beiruti-Bold", size: compact ? 11 : 12, relativeTo: .caption))
                .lineLimit(singleLine ? 1 : (dynamicTypeSize.isAccessibilitySize ? nil : 2))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: singleLine, vertical: !singleLine)
        }
        .foregroundStyle(foregroundColor)
        .padding(.horizontal, compact ? 6.5 : 7.5)
        .padding(.vertical, compact ? 2.5 : 3)
        .background(backgroundColor, in: shape)
        .overlay {
            shape
                .strokeBorder(borderColor, lineWidth: contrast == .increased ? 1.25 : 0.6)
                .allowsHitTesting(false)
        }
        .fixedSize(horizontal: singleLine, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(text)
        .allowsHitTesting(false)
    }
}

/// Precision hairline divider that smoothly feathers out at both logical edges,
/// keeping the card's horizontal rhythm weightless across Arabic RTL and English LTR.
@available(iOS 15.0, *)
struct PPUniversalFadedHairline: View {
    var tint: Color = .ppSeparator
    var height: CGFloat = 0.75

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let coreColor = contrast == .increased ? Color.ppTextPrimary.opacity(0.65) : tint
        let edgeColor = coreColor.opacity(0)
        let midColor = coreColor.opacity(0.45)
        LinearGradient(
            stops: [
                .init(color: edgeColor, location: 0.0),
                .init(color: midColor, location: 0.16),
                .init(color: coreColor, location: 0.50),
                .init(color: midColor, location: 0.84),
                .init(color: edgeColor, location: 1.0)
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
        .frame(maxWidth: .infinity)
        .frame(height: contrast == .increased ? 1.0 : height)
        .accessibilityHidden(true)
    }
}

// MARK: - Public SwiftUI API

public enum PPUniversalCardContext: Equatable {
    case ads
    case homeAds
    case market
    case food
    case accessory
    case services
    case vets
    case adopt
    case savedForLater

    var isAdvertisement: Bool {
        self == .ads || self == .homeAds
    }

    var isServiceLike: Bool {
        self == .services || self == .vets
    }

    var isCatalogCommerce: Bool {
        self == .market || self == .food || self == .accessory
    }
}

public enum PPUniversalCardLayout: Equatable {
    case pinterest
    case vertical
    case market
    case focus
    case fullWidth
    case horizontalRow

    var isHorizontal: Bool {
        self == .fullWidth || self == .horizontalRow
    }
}

/// Keeps border contrast specific to the surface hosting the shared card.
/// The `porders` spelling is retained as the public presentation contract.
public enum PPUniversalCardBorderMode: Equatable {
    case pordersDefault
    case pordersDataView
    case pordersForHomeView
}

public enum PPUniversalCardDiscountStyle: Equatable {
    case badge
    case inline
}

public enum PPUniversalCardGender: String, Equatable {
    case male
    case female
    case undefined
}

public struct PPUniversalCardPalette {
    public var primary: Color
    public var primaryDarker: Color
    public var primaryShiner: Color
    public var onPrimary: Color
    public var diffColor: Color
    public var accent: Color
    public var surface: Color
    public var cardColor: Color
    public var groupedSurface: Color
    public var ink: Color
    public var secondaryInk: Color
    public var success: Color
    public var warning: Color
    public var destructive: Color

    public init(
        primary: Color,
        primaryDarker: Color,
        primaryShiner: Color,
        onPrimary: Color,
        diffColor: Color,
        accent: Color,
        surface: Color,
        cardColor: Color,
        groupedSurface: Color,
        ink: Color,
        secondaryInk: Color,
        success: Color,
        warning: Color,
        destructive: Color
    ) {
        self.primary = primary
        self.primaryDarker = primaryDarker
        self.primaryShiner = primaryShiner
        self.onPrimary = onPrimary
        self.diffColor = diffColor
        self.accent = accent
        self.surface = surface
        self.cardColor = cardColor
        self.groupedSurface = groupedSurface
        self.ink = ink
        self.secondaryInk = secondaryInk
        self.success = success
        self.warning = warning
        self.destructive = destructive
    }

    public static let purePets = PPUniversalCardPalette(
        primary: .ppBrandPrimary,
        primaryDarker: .ppPressedAction,
        primaryShiner: .ppPrimaryShiner,
        onPrimary: .white,
        diffColor: .ppPrimaryShiner,
        accent: .ppBrandPrimary,
        surface: .ppSurfaceRaised,
        cardColor: .ppForeground,
        groupedSurface: .ppSurfaceElevated,
        ink: .ppTextPrimary,
        secondaryInk: .ppTextTertiary,
        success: .ppSuccess,
        warning: .ppWarning,
        destructive: .ppError
    )

    public static let petCare = PPUniversalCardPalette(
        primary: .ppCarePrimaryAction,
        primaryDarker: .ppCarePressedAction,
        primaryShiner: .ppCareSoftSurface,
        onPrimary: .white,
        diffColor: .ppCareAccent,
        accent: .ppCareAccent,
        surface: .ppSurfaceRaised,
        cardColor: .ppForeground,
        groupedSurface: .ppSurfaceElevated,
        ink: .ppTextPrimary,
        secondaryInk: .ppTextTertiary,
        success: .ppSuccess,
        warning: .ppWarning,
        destructive: .ppError
    )
}

public struct PPUniversalAvailability: Equatable {
    public enum Tone: Equatable {
        case neutral
        case available
        case limited
        case unavailable
        case used
    }

    public var text: String
    public var tone: Tone
    public var metaText: String?
    public var metaSystemImage: String?

    public init(
        text: String,
        tone: Tone = .neutral,
        metaText: String? = nil,
        metaSystemImage: String? = nil
    ) {
        self.text = text
        self.tone = tone
        self.metaText = metaText
        self.metaSystemImage = metaSystemImage
    }
}

public struct PPUniversalCardModel: Identifiable, Equatable {
    public var id: String
    public var title: String
    public var subtitle: String?
    public var imageURL: URL?
    public var videoURL: URL?
    public var placeholderImageName: String?
    public var placeholderSystemImage: String
    public var price: Decimal?
    public var originalPrice: Decimal?
    public var priceText: String?
    public var currencyCode: String
    public var badgeText: String?
    public var reasonText: String?
    public var discountText: String?
    public var availability: PPUniversalAvailability?
    public var gender: PPUniversalCardGender?
    public var isFavorite: Bool
    public var favoriteDocumentID: String? = nil
    public var isOwner: Bool
    public var isPubliclyVisible: Bool
    public var isSkeleton: Bool
    public var quantity: Int
    public var stock: Int?
    public var usesQuantityControl: Bool
    public var prefersContainedImage: Bool
    public var prefersEdgeToEdgeMedia: Bool
    public var prefersNavigationChevron: Bool
    public var preferredAspectRatio: CGFloat
    public var hasVariants: Bool
    public var variantInfoText: String?
    public var variantInfoIconName: String?
    /// The card stands for a variant family, so no quantity can be committed from
    /// the card itself. The primary action resolves a variant first.
    public var requiresVariantSelection: Bool

    public init(
        id: String,
        title: String,
        subtitle: String? = nil,
        imageURL: URL? = nil,
        videoURL: URL? = nil,
        placeholderImageName: String? = nil,
        placeholderSystemImage: String = "pawprint.fill",
        price: Decimal? = nil,
        originalPrice: Decimal? = nil,
        priceText: String? = nil,
        currencyCode: String = "QAR",
        badgeText: String? = nil,
        reasonText: String? = nil,
        discountText: String? = nil,
        availability: PPUniversalAvailability? = nil,
        gender: PPUniversalCardGender? = nil,
        isFavorite: Bool = false,
        isOwner: Bool = false,
        isPubliclyVisible: Bool = true,
        isSkeleton: Bool = false,
        quantity: Int = 0,
        stock: Int? = nil,
        usesQuantityControl: Bool = false,
        prefersContainedImage: Bool = false,
        prefersEdgeToEdgeMedia: Bool = false,
        prefersNavigationChevron: Bool = false,
        preferredAspectRatio: CGFloat = 0.82,
        hasVariants: Bool = false,
        variantInfoText: String? = nil,
        variantInfoIconName: String? = nil,
        requiresVariantSelection: Bool = false
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.imageURL = imageURL
        self.videoURL = videoURL
        self.placeholderImageName = placeholderImageName
        self.placeholderSystemImage = placeholderSystemImage
        self.price = price
        self.originalPrice = originalPrice
        self.priceText = priceText
        self.currencyCode = currencyCode
        self.badgeText = badgeText
        self.reasonText = reasonText
        self.discountText = discountText
        self.availability = availability
        self.gender = gender
        self.isFavorite = isFavorite
        self.isOwner = isOwner
        self.isPubliclyVisible = isPubliclyVisible
        self.isSkeleton = isSkeleton
        self.quantity = max(0, quantity)
        self.stock = stock.map { max(0, $0) }
        self.usesQuantityControl = usesQuantityControl
        self.prefersContainedImage = prefersContainedImage
        self.prefersEdgeToEdgeMedia = prefersEdgeToEdgeMedia
        self.prefersNavigationChevron = prefersNavigationChevron
        self.preferredAspectRatio = preferredAspectRatio
        self.hasVariants = hasVariants
        self.variantInfoText = variantInfoText
        self.variantInfoIconName = variantInfoIconName
        self.requiresVariantSelection = requiresVariantSelection
    }
}

public struct PPUniversalCardActions {
    public var onTap: ((PPUniversalCardModel) -> Void)?
    public var onShare: ((PPUniversalCardModel) -> Void)?
    public var onFavorite: ((PPUniversalCardModel, Bool) -> Void)?
    public var onEdit: ((PPUniversalCardModel) -> Void)?
    public var onVisibilityToggle: ((PPUniversalCardModel) -> Void)?
    public var onDelete: ((PPUniversalCardModel) -> Void)?
    public var onQuantityChange: ((PPUniversalCardModel, Int) -> Void)?
    public var onNotifyWhenAvailable: ((PPUniversalCardModel) async -> Bool)?
    public var onMoveToCart: ((PPUniversalCardModel) -> Void)?

    public init(
        onTap: ((PPUniversalCardModel) -> Void)? = nil,
        onShare: ((PPUniversalCardModel) -> Void)? = nil,
        onFavorite: ((PPUniversalCardModel, Bool) -> Void)? = nil,
        onEdit: ((PPUniversalCardModel) -> Void)? = nil,
        onVisibilityToggle: ((PPUniversalCardModel) -> Void)? = nil,
        onDelete: ((PPUniversalCardModel) -> Void)? = nil,
        onQuantityChange: ((PPUniversalCardModel, Int) -> Void)? = nil,
        onNotifyWhenAvailable: ((PPUniversalCardModel) async -> Bool)? = nil,
        onMoveToCart: ((PPUniversalCardModel) -> Void)? = nil
    ) {
        self.onTap = onTap
        self.onShare = onShare
        self.onFavorite = onFavorite
        self.onEdit = onEdit
        self.onVisibilityToggle = onVisibilityToggle
        self.onDelete = onDelete
        self.onQuantityChange = onQuantityChange
        self.onNotifyWhenAvailable = onNotifyWhenAvailable
        self.onMoveToCart = onMoveToCart
    }
}

// MARK: - Home Shelf Entrance

fileprivate struct PPUniversalHomeShelfEntranceState: Equatable {
    static let settled = PPUniversalHomeShelfEntranceState(
        isEnabled: false,
        isPresented: true,
        ordinal: 0
    )

    let isEnabled: Bool
    let isPresented: Bool
    let ordinal: Int

    var cappedOrdinal: Int {
        min(max(ordinal, 0), 3)
    }
}

private struct PPUniversalHomeShelfEntranceKey: EnvironmentKey {
    static let defaultValue = PPUniversalHomeShelfEntranceState.settled
}

fileprivate extension EnvironmentValues {
    var ppUniversalHomeShelfEntrance: PPUniversalHomeShelfEntranceState {
        get { self[PPUniversalHomeShelfEntranceKey.self] }
        set { self[PPUniversalHomeShelfEntranceKey.self] = newValue }
    }
}

private struct PPUniversalHomeShelfPlacement: ViewModifier {
    let state: PPUniversalHomeShelfEntranceState

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection

    func body(content: Content) -> some View {
        content
            .scaleEffect(
                isStaged ? stagedScale : 1,
                anchor: semanticShelfAnchor
            )
            .rotation3DEffect(
                .degrees(isStaged ? stagedYaw : 0),
                axis: (x: 0, y: 1, z: 0),
                anchor: semanticShelfAnchor,
                perspective: 0.68
            )
            .rotationEffect(
                .degrees(isStaged ? stagedRoll : 0),
                anchor: semanticShelfAnchor
            )
            .offset(
                x: isStaged ? stagedHorizontalTravel : 0,
                y: isStaged ? stagedVerticalTravel : 0
            )
            .animation(placementAnimation, value: state.isPresented)
    }

    private var isStaged: Bool {
        state.isEnabled && !state.isPresented && !reduceMotion
    }

    private var tier: CGFloat {
        CGFloat(state.cappedOrdinal)
    }

    private var semanticSign: CGFloat {
        layoutDirection == .rightToLeft ? -1 : 1
    }

    private var semanticShelfAnchor: UnitPoint {
        UnitPoint(
            x: layoutDirection == .rightToLeft ? 1 : 0,
            y: 0.72
        )
    }

    private var stagedScale: CGFloat {
        max(0.925, 0.968 - (tier * 0.013))
    }

    private var stagedHorizontalTravel: CGFloat {
        semanticSign * (10 + (tier * 9))
    }

    private var stagedVerticalTravel: CGFloat {
        5 + (tier * 3)
    }

    private var stagedYaw: Double {
        Double(semanticSign) * (2.8 + (Double(tier) * 1.15))
    }

    private var stagedRoll: Double {
        Double(semanticSign) * (-0.8 + (Double(tier) * 0.55))
    }

    private var placementAnimation: Animation? {
        guard state.isEnabled, !reduceMotion else { return nil }
        return .spring(
            response: 0.52,
            dampingFraction: 0.74,
            blendDuration: 0.08
        )
        .delay(0.025 + (Double(state.cappedOrdinal) * 0.055))
    }
}

private struct PPUniversalHomeShelfMediaSettle: ViewModifier {
    let state: PPUniversalHomeShelfEntranceState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(state.isEnabled && !state.isPresented && !reduceMotion ? 0.86 : 1)
            .animation(
                state.isEnabled && !reduceMotion
                    ? .easeOut(duration: 0.20).delay(Double(state.cappedOrdinal) * 0.035)
                    : nil,
                value: state.isPresented
            )
    }
}

private struct PPUniversalHomeShelfInformationDock: ViewModifier {
    let state: PPUniversalHomeShelfEntranceState

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection

    func body(content: Content) -> some View {
        content
            .scaleEffect(
                x: isStaged ? 0.985 : 1,
                y: isStaged ? 0.975 : 1,
                anchor: .top
            )
            .offset(
                x: isStaged ? semanticSign * (4 + tier) : 0,
                y: isStaged ? 8 + tier : 0
            )
            .animation(informationAnimation, value: state.isPresented)
    }

    private var isStaged: Bool {
        state.isEnabled && !state.isPresented && !reduceMotion
    }

    private var tier: CGFloat {
        CGFloat(state.cappedOrdinal)
    }

    private var semanticSign: CGFloat {
        layoutDirection == .rightToLeft ? -1 : 1
    }

    private var informationAnimation: Animation? {
        guard state.isEnabled, !reduceMotion else { return nil }
        return .spring(
            response: 0.44,
            dampingFraction: 0.80,
            blendDuration: 0.05
        )
        .delay(0.085 + (Double(state.cappedOrdinal) * 0.055))
    }
}

extension View {
    // Home owns this one-shot phase. There is intentionally no onAppear or
    // geometry trigger here: cells created later by horizontal scrolling see
    // `isPresented == true` and are rendered directly in their settled pose.
    func ppUniversalHomeShelfEntrance(
        isPresented: Bool,
        ordinal: Int
    ) -> some View {
        let state = PPUniversalHomeShelfEntranceState(
            isEnabled: true,
            isPresented: isPresented,
            ordinal: ordinal
        )
        return environment(\.ppUniversalHomeShelfEntrance, state)
            .modifier(PPUniversalHomeShelfPlacement(state: state))
    }
}

@available(iOS 16.0, *)
public struct PPUniversalCardView: View {
    @StateObject private var store: PPUniversalCardStore
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.isHomeFeedShelf) private var isHomeFeedShelf
    private var homeCardSizing = HomeUniversalCardSizing()
    private let legacyViewModel: PPUniversalCellViewModel?
    private let legacyDelegate: PPUniversalCellDelegate?
    private let legacyContext: PPCellContext?
    private let legacyLayoutMode: PPManagerCellLayoutMode?
    private let legacyDiscountMode: PPDiscountStyle?
    private let legacyImageLoader: PPImageLoader?
    private let legacyHideTopBadge: Bool
    private let legacyShowsSubtitle: Bool
    private let legacyForceShowsOwnerMenuButton: Bool
    private let legacyDataViewPresentation: Bool
    private let legacyIsHomePresentation: Bool
    private let legacyOnTap: (() -> Void)?
    private let legacyOnQuantityChange: ((Int) -> Void)?
    private let legacyCartCommit: PPUniversalCartCommit?

    public init(
        model: PPUniversalCardModel,
        context: PPUniversalCardContext,
        layout: PPUniversalCardLayout,
        discountStyle: PPUniversalCardDiscountStyle = .badge,
        borderMode: PPUniversalCardBorderMode = .pordersDefault,
        palette: PPUniversalCardPalette = .purePets,
        actions: PPUniversalCardActions = .init()
    ) {
        _store = StateObject(
            wrappedValue: PPUniversalCardStore(
                model: model,
                context: context,
                layout: layout,
                discountStyle: discountStyle,
                borderMode: borderMode,
                palette: palette,
                actions: actions
            )
        )
        legacyViewModel = nil
        legacyDelegate = nil
        legacyContext = nil
        legacyLayoutMode = nil
        legacyDiscountMode = nil
        legacyImageLoader = nil
        legacyHideTopBadge = false
        legacyShowsSubtitle = false
        legacyForceShowsOwnerMenuButton = false
        legacyDataViewPresentation = false
        legacyIsHomePresentation = false
        legacyOnTap = nil
        legacyOnQuantityChange = nil
        legacyCartCommit = nil
    }

    init(
        viewModel: PPUniversalCellViewModel,
        delegate: PPUniversalCellDelegate?,
        context: PPCellContext,
        layoutMode: PPManagerCellLayoutMode,
        discountMode: PPDiscountStyle = .badge,
        imageLoader: PPImageLoader? = nil,
        hideTopBadge: Bool = false,
        showsSubtitle: Bool = false,
        forceShowsOwnerMenuButton: Bool = false,
        dataViewPresentation: Bool = false,
        isHomePresentation: Bool = false,
        borderMode: PPUniversalCardBorderMode = .pordersDefault,
        palette: PPUniversalCardPalette = .purePets,
        onTap: (() -> Void)? = nil,
        onQuantityChange: ((Int) -> Void)? = nil,
        onCartCommit: PPUniversalCartCommit? = nil
    ) {
        _store = StateObject(wrappedValue: {
            let snapshot = PPUniversalLegacyCardSnapshot(
                viewModel: viewModel,
                delegate: delegate,
                context: context,
                layoutMode: layoutMode,
                discountMode: discountMode,
                hideTopBadge: hideTopBadge,
                showsSubtitle: showsSubtitle,
                dataViewPresentation: dataViewPresentation
            )
            let delegateUsesHomePresentation: Bool
            let delegateUsesNovaPresentation: Bool
            if let delegate,
               let object = delegate as? NSObject {
                let isHome = NSClassFromString("PPHomeViewController").map { object.isKind(of: $0) } ?? false
                let isNova = NSClassFromString("PPNovaProductMessageCell").map { object.isKind(of: $0) } ?? false
                delegateUsesHomePresentation = isHome || isNova
                delegateUsesNovaPresentation = isNova
            } else {
                delegateUsesHomePresentation = false
                delegateUsesNovaPresentation = false
            }
            let initiallySavedForLater =
                snapshot.showsSaveForLater &&
                !snapshot.model.isSkeleton &&
                !snapshot.model.id.isEmpty &&
                PPSaveForLaterManager.shared().isItemSaved(snapshot.model.id)
            let initialStore = PPUniversalCardStore(
                model: snapshot.model,
                context: snapshot.context,
                layout: snapshot.layout,
                discountStyle: snapshot.discountStyle,
                borderMode: borderMode,
                palette: palette,
                actions: .init(),
                initialIsSuggestionsAd: snapshot.isSuggestionsAd,
                initialIsNearbyAdsSection: snapshot.isNearbyAdsSection,
                initialIsHomePresentation:
                    isHomePresentation || delegateUsesHomePresentation,
                initialIsNovaPresentation: delegateUsesNovaPresentation,
                initialNovaDescriptionText: delegateUsesNovaPresentation
                    ? PPUniversalCellSwiftUIBridge.descriptionText(for: viewModel)
                    : nil,
                initialIsSavedForLater: initiallySavedForLater
            )
            initialStore.viewModel = viewModel
            initialStore.delegate = delegate
            initialStore.imageLoader = imageLoader
            initialStore.imagePlaceholder = snapshot.imagePlaceholder
            initialStore.imageSignature = snapshot.imageSignature
            initialStore.favoriteCollection = snapshot.favoriteCollection
            initialStore.showsFavorite = snapshot.showsFavorite
            initialStore.showsSaveForLater = snapshot.showsSaveForLater
            initialStore.showsOwnerMenu =
                viewModel.isOwner && forceShowsOwnerMenuButton
            initialStore.cardTap = onTap
            initialStore.quantityChange = onQuantityChange
            initialStore.cartCommit = onCartCommit
            return initialStore
        }())
        legacyViewModel = viewModel
        legacyDelegate = delegate
        legacyContext = context
        legacyLayoutMode = layoutMode
        legacyDiscountMode = discountMode
        legacyImageLoader = imageLoader
        legacyHideTopBadge = hideTopBadge
        legacyShowsSubtitle = showsSubtitle
        legacyForceShowsOwnerMenuButton = forceShowsOwnerMenuButton
        legacyDataViewPresentation = dataViewPresentation
        legacyIsHomePresentation = isHomePresentation
        legacyOnTap = onTap
        legacyOnQuantityChange = onQuantityChange
        legacyCartCommit = onCartCommit
    }

    public var body: some View {
        PPUniversalCardRenderer(
            store: store,
            usesIntrinsicDiscoveryHeight: isHomeFeedShelf || !store.isHomePresentation || legacyDataViewPresentation
        )
            .frame(minHeight: minimumHeight)
            .modifier(PPUniversalCardDirectActionSurface(store: store))
            .onAppear {
                // Reconcile after lazy eviction or an off-screen cart change.
                if legacyIsHomePresentation { store.refreshCartQuantity() }
            }
            .onChange(of: legacySourceSignature) { _ in
                // The initializer is the first-render authority. Only a real
                // legacy input change reaches configure, and the store moves
                // that publication to the next main-run-loop turn.
                store.scheduleLegacySourceSync {
                    syncLegacySource()
                }
            }
            .onReceive(
                NotificationCenter.default.publisher(
                    for: Notification.Name("CartUpdated")
                )
            ) { _ in
                store.refreshCartQuantity()
            }
            .onReceive(
                NotificationCenter.default.publisher(
                    for: Notification.Name("PPSaveForLaterUpdatedNotification")
                )
            ) { _ in
                store.refreshSavedForLaterState()
            }
    }

    private var isAdsMode: Bool {
        store.context.isAdvertisement || store.isSuggestionsAd
    }

    private var isProductCommerce: Bool {
        store.context.isCatalogCommerce ||
            store.context == .market ||
            store.context == .accessory ||
            store.context == .savedForLater ||
            store.viewModel?.modelContext == .forMarket ||
            store.viewModel?.modelContext == .forContextAccessory ||
            (store.viewModel?.modelObject is PetAccessory) ||
            store.model.usesQuantityControl
    }

    private var minimumHeight: CGFloat {
        let isFood = store.context == .food ||
            (store.context.isCatalogCommerce &&
                (store.viewModel?.modelContext == .forFood ||
                    (store.viewModel?.modelObject as? PetAccessory)?.isFood == true))
        if store.layout != .focus,
           (isProductCommerce || isFood || isAdsMode || store.layout == .pinterest),
           (isHomeFeedShelf || !store.isHomePresentation || legacyDataViewPresentation) {
            return 0
        }
        // Service folios size to their content. Other modes keep their existing
        // media-led sizing, including veterinary cards.
        if store.context == .services {
            return store.layout == .focus ? (dynamicTypeSize.isAccessibilitySize ? 780 : 500) : 0
        }
        if store.layout == .focus {
            return dynamicTypeSize.isAccessibilitySize ? 780 : 500
        }
        if store.layout.isHorizontal {
            return dynamicTypeSize.isAccessibilitySize ? 540 : 184
        }
        if store.isHomePresentation && !isHomeFeedShelf {
            return homeCardSizing.height(isAdvertisement: isAdsMode)
        }
        if store.model.isSkeleton && store.context.isCatalogCommerce {
            return 340
        }
        let baseHeight: CGFloat = dynamicTypeSize.isAccessibilitySize ? 508 : 340
        return isAdsMode ? (baseHeight - 40) : baseHeight
    }

    private var legacySourceSignature: String {
        guard let legacyViewModel,
              let legacyContext,
              let legacyLayoutMode,
              let legacyDiscountMode else {
            return "model"
        }
        return [
            "\(Unmanaged.passUnretained(legacyViewModel).toOpaque())",
            "\(legacyContext.rawValue)",
            "\(legacyLayoutMode.rawValue)",
            "\(legacyDiscountMode.rawValue)",
            legacyHideTopBadge ? "1" : "0",
            legacyShowsSubtitle ? "1" : "0",
            legacyForceShowsOwnerMenuButton ? "1" : "0",
            legacyDataViewPresentation ? "1" : "0",
            legacyIsHomePresentation ? "1" : "0",
            (legacyDataViewPresentation || legacyIsHomePresentation) ? "notification-owned" : "\(PPUniversalCellSwiftUIBridge.cartQuantity(for: legacyViewModel))"
        ].joined(separator: "|")
    }

    private func syncLegacySource() {
        guard let legacyViewModel,
              let legacyContext,
              let legacyLayoutMode,
              let legacyDiscountMode else {
            return
        }
        store.delegate = legacyDelegate
        store.cardTap = legacyOnTap
        store.quantityChange = legacyOnQuantityChange
        store.cartCommit = legacyCartCommit
        store.configure(
            viewModel: legacyViewModel,
            context: legacyContext,
            layout: legacyLayoutMode,
            discountStyle: legacyDiscountMode,
            imageLoader: legacyImageLoader,
            hideTopBadge: legacyHideTopBadge,
            showsSubtitle: legacyShowsSubtitle,
            forceShowsOwnerMenuButton: legacyForceShowsOwnerMenuButton,
            dataViewPresentation: legacyDataViewPresentation
        )
        if legacyIsHomePresentation {
            store.isHomePresentation = true
        }
    }
}

@available(iOS 16.0, *)
@MainActor
private struct PPUniversalLegacyCardSnapshot {
    let model: PPUniversalCardModel
    let context: PPUniversalCardContext
    let layout: PPUniversalCardLayout
    let discountStyle: PPUniversalCardDiscountStyle
    let imagePlaceholder: UIImage?
    let imageSignature: String
    let favoriteCollection: String
    let showsFavorite: Bool
    let showsSaveForLater: Bool
    let isSuggestionsAd: Bool
    let isNearbyAdsSection: Bool

    private static let nearbyAdsPPSectionRawValue = 5

    init(
        viewModel: PPUniversalCellViewModel,
        delegate: PPUniversalCellDelegate?,
        context objcContext: PPCellContext,
        layoutMode objcLayout: PPManagerCellLayoutMode,
        discountMode objcDiscountStyle: PPDiscountStyle,
        hideTopBadge: Bool,
        showsSubtitle: Bool,
        dataViewPresentation: Bool
    ) {
        let resolvedContext = Self.cardContext(objcContext)
        let isAdLike =
            PPUniversalCellSwiftUIBridge.isAdvertisementViewModel(viewModel)
        let isSuggestions =
            PPUniversalCellSwiftUIBridge.isSuggestionsSection(
                for: viewModel,
                delegate: delegate
            )
        let isSuggestionsAd = isSuggestions && isAdLike
        let resolvedLayout = Self.resolvedLayout(
            objcLayout,
            viewModel: viewModel,
            dataViewPresentation: dataViewPresentation,
            isSuggestionsAd: isSuggestionsAd
        )
        let horizontal = resolvedLayout.isHorizontal
        let stableID = viewModel.modelID?.isEmpty == false
            ? viewModel.modelID!
            : "model-\(Unmanaged.passUnretained(viewModel).toOpaque())"
        let usesQuantity =
            PPUniversalCellSwiftUIBridge.usesQuantityControl(for: viewModel)
        let stock = usesQuantity
            ? PPUniversalCellSwiftUIBridge.stockLimit(for: viewModel)
            : nil
        let cartQuantity = usesQuantity
            ? PPUniversalCellSwiftUIBridge.cartQuantity(for: viewModel)
            : 0
        let supportsDiscount =
            PPUniversalCellSwiftUIBridge.showsDiscountPresentation(
                for: viewModel
            )
        let finalPrice =
            viewModel.finalPrice?.decimalValue ?? viewModel.price?.decimalValue
        let basePrice = viewModel.price?.decimalValue
        let originalPrice =
            supportsDiscount && basePrice != finalPrice ? basePrice : nil
        let subtitle = PPUniversalCellSwiftUIBridge.displaySubtitle(
            for: viewModel,
            context: objcContext,
            horizontalLayout: horizontal,
            dataViewPresenter: dataViewPresentation,
            showsSubtitle: showsSubtitle
        )
        var resolvedSubtitle: String? = nil
        if dataViewPresentation {
            if isAdLike {
                let location = viewModel.location.trimmingCharacters(
                    in: .whitespacesAndNewlines
                )
                resolvedSubtitle = location.isEmpty
                    ? PPUniversalCardStore.localized(
                        "ad_no_location_placeholder",
                        fallback: "Location not specified"
                    )
                    : location
            } else {
                resolvedSubtitle = subtitle
            }
        }
        let availabilityText = PPUniversalCellSwiftUIBridge.availabilityText(
            for: viewModel,
            context: objcContext,
            horizontalLayout: horizontal,
            dataViewPresenter: dataViewPresentation
        )
        let metadata = PPUniversalCellSwiftUIBridge.metadataText(for: viewModel)
        let metadataIcon =
            PPUniversalCellSwiftUIBridge.metadataSystemImage(for: viewModel)
        let reason = viewModel.isOwner &&
            !viewModel.isPubliclyVisible &&
            !hideTopBadge
            ? PPUniversalCardStore.localized(
                "listing_hidden_badge",
                fallback: "Hidden"
            )
            : nil
        var resolvedMetadata = isAdLike ? nil : metadata
        var resolvedMetadataIcon = isAdLike ? nil : metadataIcon
        if objcContext == .forServices {
            let trimmedRating = resolvedMetadata?.trimmingCharacters(
                in: .whitespacesAndNewlines
            )
            if trimmedRating?.isEmpty != false ||
                (Double(trimmedRating ?? "") ?? 0) <= 0 {
                resolvedMetadata = nil
                resolvedMetadataIcon = nil
            } else if resolvedMetadataIcon == nil ||
                        resolvedMetadataIcon!.isEmpty {
                resolvedMetadataIcon = "star.fill"
            }
        }
        let hasAvailabilityText = availabilityText?.isEmpty == false
        let hasMetadata = resolvedMetadata?.isEmpty == false
        let availability = (hasAvailabilityText || hasMetadata)
            ? PPUniversalAvailability(
                text: availabilityText ?? "",
                tone: Self.availabilityTone(
                    PPUniversalCellSwiftUIBridge.availabilityTone(
                        for: viewModel,
                        context: objcContext
                    )
                ),
                metaText: resolvedMetadata,
                metaSystemImage: resolvedMetadataIcon
            )
            : nil
        let gender = resolvedContext.isAdvertisement
            ? Self.cardGender(
                PPUniversalCellSwiftUIBridge.advertisementGenderValue(
                    for: viewModel
                )
            )
            : nil
        let discountText = supportsDiscount && !viewModel.discountText.isEmpty
            ? viewModel.discountText
            : nil
        self.model = PPUniversalCardModel(
            id: stableID,
            title: viewModel.title,
            subtitle: resolvedSubtitle?.isEmpty == false
                ? resolvedSubtitle
                : nil,
            imageURL: viewModel.imageURL.flatMap(URL.init(string:)),
            videoURL: viewModel.isVideoMedia
                ? viewModel.videoURL.flatMap(URL.init(string:))
                : nil,
            placeholderSystemImage: "pawprint.fill",
            price: resolvedContext == .adopt ? nil : finalPrice,
            originalPrice: resolvedContext == .adopt ? nil : originalPrice,
            priceText: resolvedContext == .adopt || viewModel.priceText.isEmpty
                ? nil
                : viewModel.priceText,
            currencyCode: viewModel.currencyCode.isEmpty
                ? "QAR"
                : viewModel.currencyCode,
            badgeText: nil,
            reasonText: reason,
            discountText: discountText,
            availability: availability,
            gender: gender,
            isFavorite: false,
            isOwner: viewModel.isOwner,
            isPubliclyVisible: viewModel.isPubliclyVisible,
            isSkeleton: viewModel.isSkeleton,
            quantity: cartQuantity,
            stock: stock,
            usesQuantityControl: usesQuantity,
            prefersContainedImage:
                PPUniversalCellSwiftUIBridge.prefersContainedImage(
                    for: viewModel
                ),
            preferredAspectRatio: {
                if viewModel.imageSize.width > 0 &&
                    viewModel.imageSize.height > 0 {
                    return viewModel.imageSize.height / viewModel.imageSize.width
                } else if viewModel.preferredAspectRatio > 0 {
                    return CGFloat(viewModel.preferredAspectRatio)
                } else {
                    return 0.82
                }
            }(),
            hasVariants: viewModel.hasVariants,
            variantInfoText: viewModel.variantInfoText,
            variantInfoIconName: viewModel.variantInfoIconName,
            requiresVariantSelection:
                PPUniversalCellSwiftUIBridge.requiresVariantSelection(
                    for: viewModel
                )
        )
        self.context = resolvedContext
        self.layout = resolvedLayout
        self.discountStyle = objcDiscountStyle == .plain ? .inline : .badge
        self.imagePlaceholder =
            viewModel.placeholder ?? UIImage(named: "PawPlaceholderCell")
        self.imageSignature = [
            stableID,
            viewModel.imageURL ?? "",
            viewModel.blurHash
        ].joined(separator: "|")
        self.favoriteCollection =
            PPUniversalCellSwiftUIBridge.favoritesCollection(for: objcContext)
        let showsLeadingAction = !viewModel.isOwner && viewModel.modelID?.isEmpty == false
        if resolvedContext == .savedForLater {
            self.showsSaveForLater = false
            self.showsFavorite = false
        } else {
            self.showsSaveForLater = false
            self.showsFavorite = showsLeadingAction
        }
        self.isSuggestionsAd = isSuggestionsAd
        self.isNearbyAdsSection =
            viewModel.ppSection.rawValue == Self.nearbyAdsPPSectionRawValue
    }

    private static func resolvedLayout(
        _ layout: PPManagerCellLayoutMode,
        viewModel: PPUniversalCellViewModel,
        dataViewPresentation: Bool,
        isSuggestionsAd: Bool
    ) -> PPUniversalCardLayout {
        if isSuggestionsAd {
            return .market
        }
        if layout.rawValue == 9_001 {
            return dataViewPresentation ? .focus : .market
        }
        if layout == .cellLayoutModeHorizontalRow && !dataViewPresentation {
            if PPUniversalCellSwiftUIBridge.isAccessoryViewModel(viewModel) {
                return .market
            }
            if PPUniversalCellSwiftUIBridge.isServiceLike(viewModel) {
                return .market
            }
            if PPUniversalCellSwiftUIBridge.isAdvertisementViewModel(viewModel) {
                return .market
            }
        }
        switch layout {
        case .cellLayoutModePinterest:
            return dataViewPresentation ? .pinterest : .market
        case .cellLayoutModeFullWidth:
            return .fullWidth
        case .cellLayoutModeHorizontalRow:
            return .horizontalRow
        case .cellLayoutModeVertical:
            return dataViewPresentation ? .vertical : .market
        case .cellLayoutModeMarket:
            return .market
        default:
            return .market
        }
    }

    private static func cardContext(
        _ context: PPCellContext
    ) -> PPUniversalCardContext {
        switch context {
        case .forAds:
            return .ads
        case .forHomeAds:
            return .homeAds
        case .forMarket:
            return .market
        case .forContextAccessory:
            return .accessory
        case .forFood:
            return .food
        case .forServices:
            return .services
        case .forVets:
            return .vets
        case .forAdopt:
            return .adopt
        case .forSavedForLater:
            return .savedForLater
        default:
            return .market
        }
    }

    private static func availabilityTone(
        _ tone: PPUniversalAvailabilityTone
    ) -> PPUniversalAvailability.Tone {
        switch tone.rawValue {
        case 1:
            return .available
        case 2:
            return .limited
        case 3:
            return .unavailable
        case 4:
            return .used
        default:
            return .neutral
        }
    }

    private static func cardGender(
        _ value: String?
    ) -> PPUniversalCardGender? {
        guard let value else {
            return nil
        }
        return PPUniversalCardGender(rawValue: value)
    }
}

// MARK: - Stable State

typealias PPUniversalCartCommit = (Int, @escaping PPUniversalCartCompletion) -> Void

private enum PPUniversalCartPhase: Equatable {
    case idle
    case pending(UUID, from: Int, to: Int)
    case confirmed(UUID)
    case failed

    var pending: Bool {
        if case .pending = self { return true }
        return false
    }
}

private struct PPUniversalVariantSelection: Identifiable {
    let id = UUID()
    let accessory: PetAccessory
}

private final class PPUniversalUIKitReferences {
    weak var imageView: UIImageView?
    weak var imageContainer: PPUniversalGradientView?
    weak var tapHaloLayer: CAGradientLayer?
}

// Feed cards are transient. Remember when a document was checked, never a
// second copy of its value. Detail-screen writes also update Firestore's local
// cache, even when no card is mounted to receive favorite notifications.
@available(iOS 16.0, *)
@MainActor
private final class PPFeedFavoriteReads {
    static let shared = PPFeedFavoriteReads()
    typealias Reply = (Bool, Bool) -> Void
    private struct Key: Hashable {
        let uid: String
        let collection: String
        let item: String
    }
    private final class Flight {
        var replies: [Reply] = []
    }
    private var checked: [Key: TimeInterval] = [:]
    private var pending: [Key: Flight] = [:]
    private var account = PPUniversalCellSwiftUIBridge.favoriteUserID()
    private var authHandle: AuthStateDidChangeListenerHandle?
    private let uptime: () -> TimeInterval

    private init(uptime: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) {
        self.uptime = uptime
        authHandle = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            self?.switchAccount(user?.uid ?? "")
        }
        let center = NotificationCenter.default
        _ = center.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) {
            [weak self] _ in MainActor.assumeIsolated { self?.reset() }
        }
        _ = center.addObserver(forName: Notification.Name("PPUniversalFavoriteChanged"), object: nil, queue: .main) {
            [weak self] note in
            guard let info = note.userInfo, let uid = info["userID"] as? String,
                  let collection = info["collection"] as? String, let item = info["itemID"] as? String,
                  let saved = info["saved"] as? Bool else { return }
            MainActor.assumeIsolated {
                guard let self, uid == self.account else { return }
                let key = Key(uid: uid, collection: collection, item: item)
                self.checked.removeValue(forKey: key)
                self.pending.removeValue(forKey: key)?.replies.forEach { $0(true, saved) }
            }
        }
    }

    private func switchAccount(_ uid: String) {
        guard account != uid else { return }
        account = uid
        reset()
    }

    private func reset() {
        checked.removeAll()
        pending.removeAll()
    }

    func read(itemID: String, collection: String, force: Bool, reply: @escaping Reply) {
        let uid = PPUniversalCellSwiftUIBridge.favoriteUserID()
        switchAccount(uid)
        guard !uid.isEmpty, !itemID.isEmpty, !itemID.contains("/"), !collection.isEmpty,
              collection != "favoritesAdoptPets" else {
            // Adoption combines Community and legacy records, not one document.
            PPUniversalCellSwiftUIBridge.readFavorite(itemID: itemID, collection: collection, completion: reply)
            return
        }
        let key = Key(uid: uid, collection: collection, item: itemID)
        if !force, let flight = pending[key] {
            flight.replies.append(reply)
            return
        }
        let flight = Flight()
        flight.replies = (pending[key]?.replies ?? []) + [reply]
        pending[key] = flight
        func finish(_ known: Bool, _ saved: Bool) {
            guard pending[key] === flight else { return }
            pending.removeValue(forKey: key)
            guard uid == PPUniversalCellSwiftUIBridge.favoriteUserID() else { return }
            flight.replies.forEach { $0(known, saved) }
        }
        func refresh() {
            checked.removeValue(forKey: key)
            PPUniversalCellSwiftUIBridge.readFavorite(itemID: itemID, collection: collection) { [self] known, saved in
                guard pending[key] === flight, uid == PPUniversalCellSwiftUIBridge.favoriteUserID() else { return }
                if known {
                    if checked.count >= 256 { checked.removeAll(keepingCapacity: true) }
                    checked[key] = uptime()
                }
                finish(known, saved)
            }
        }
        guard !force, let last = checked[key], uptime() - last < 30 else { refresh(); return }
        Firestore.firestore().collection(kUsersCollection).document(uid).collection(collection).document(itemID)
            .getDocument(source: .cache) { [self] snapshot, error in
                DispatchQueue.main.async {
                    guard self.pending[key] === flight, uid == PPUniversalCellSwiftUIBridge.favoriteUserID() else { return }
                    guard error == nil, let snapshot else { refresh(); return }
                    finish(true, snapshot.exists)
                }
            }
    }
}

@available(iOS 16.0, *)
@MainActor
private final class PPUniversalCardStore: ObservableObject {
    @Published var model: PPUniversalCardModel
    @Published var context: PPUniversalCardContext
    @Published var layout: PPUniversalCardLayout
    @Published var discountStyle: PPUniversalCardDiscountStyle
    @Published var quantity: Int
    @Published private(set) var cartPhase: PPUniversalCartPhase = .idle
    var cartCommit: PPUniversalCartCommit?
    private var cartIsVisible = false
    @Published var isEditingQuantity = false
    @Published var isNotifyInFlight = false
    @Published var notifySucceeded = false
    @Published var savedForLaterPendingOperation: String?
    @Published var isSavedForLaterActionBlocked = false

    var isSavedForLaterMoveInFlight: Bool {
        savedForLaterPendingOperation == "move" || savedForLaterPendingOperation == "notify" || savedForLaterPendingOperation == "check"
    }
    @Published var isVideoPlaying = false
    @Published var player: AVPlayer?
    @Published var isHighlighted = false
    @Published var isSelected = false
    @Published var isRightToLeft: Bool
    @Published var isSuggestionsAd = false
    @Published var isNearbyAdsSection = false
    @Published var userBordersV2 = true
    @Published var isHomePresentation = false
    @Published var isNovaPresentation = false
    @Published var novaDescriptionText: String?
    @Published var showsOwnerRow = false
    @Published var isContextFocused = false
    @Published var isSavedForLater = false
    // Retain unknown vs. confirmed negative for reconciliation. Only a saved
    // heart (including a changed identity) or its removal changes the view.
    private(set) var favoriteStatus: Bool? {
        willSet {
            if favoriteStatus == true || newValue == true { objectWillChange.send() }
        }
    }
    @Published private(set) var favoriteBusy = false
    private var favoriteGeneration: UInt = 0
    private var loadedFavoriteIdentity = ""
    @Published var usesCarePalette = false
    @Published var variantSelection: PPUniversalVariantSelection?

    let borderMode: PPUniversalCardBorderMode
    private let defaultPalette: PPUniversalCardPalette
    @Published var palette: PPUniversalCardPalette
    let uiReferences = PPUniversalUIKitReferences()

    weak var delegate: PPUniversalCellDelegate?
    var viewModel: PPUniversalCellViewModel?
    var imageLoader: PPImageLoader?
    var imagePlaceholder: UIImage?
    var imageSignature = ""
    var favoriteCollection = "favoritesAds"
    var showsFavorite = false
    var showsSaveForLater = false
    var showsOwnerMenu = false
    var cardTap: (() -> Void)?
    var quantityChange: ((Int) -> Void)?
    var actions: PPUniversalCardActions

    private static let nearbyAdsPPSectionRawValue = 5

    private var collapseTask: Task<Void, Never>?
    private var notifyRequestID: UUID?
    private var legacySourceSyncGeneration: UInt = 0
    private var lastCardTapTimestamp: TimeInterval = 0

    init(
        model: PPUniversalCardModel,
        context: PPUniversalCardContext,
        layout: PPUniversalCardLayout,
        discountStyle: PPUniversalCardDiscountStyle,
        borderMode: PPUniversalCardBorderMode = .pordersDefault,
        palette: PPUniversalCardPalette,
        actions: PPUniversalCardActions,
        initialIsSuggestionsAd: Bool = false,
        initialIsNearbyAdsSection: Bool = false,
        initialIsHomePresentation: Bool = false,
        initialIsNovaPresentation: Bool = false,
        initialNovaDescriptionText: String? = nil,
        initialIsSavedForLater: Bool = false
    ) {
        self.model = model
        self.context = context
        self.layout = layout
        self.discountStyle = discountStyle
        self.borderMode = borderMode
        self.defaultPalette = palette
        self.palette = palette
        self.actions = actions
        self.quantity = model.quantity
        self.isRightToLeft = PPUniversalCellSwiftUIBridge.isRightToLeft()
        self.isSuggestionsAd = initialIsSuggestionsAd
        self.isNearbyAdsSection = initialIsNearbyAdsSection
        self.isHomePresentation = initialIsHomePresentation
        self.isNovaPresentation = initialIsNovaPresentation
        self.novaDescriptionText = initialNovaDescriptionText
        self.isSavedForLater = initialIsSavedForLater
        self.imagePlaceholder =
            model.placeholderImageName.flatMap { UIImage(named: $0) }
        if model.favoriteDocumentID?.isEmpty == false {
            self.showsFavorite = !model.isOwner && context != .savedForLater
            switch context {
            case .market, .food, .accessory: self.favoriteCollection = "favoritesAccessories"
            case .adopt: self.favoriteCollection = "favoritesAdoptPets"
            case .services: self.favoriteCollection = "favoritesServices"
            case .vets: self.favoriteCollection = "favoritesVets"
            default: self.favoriteCollection = "favoritesAds"
            }
        }
    }

    deinit {
        collapseTask?.cancel()
    }

    func scheduleLegacySourceSync(
        _ synchronization: @escaping () -> Void
    ) {
        legacySourceSyncGeneration &+= 1
        let scheduledGeneration = legacySourceSyncGeneration
        RunLoop.main.perform(inModes: [.common]) { [weak self] in
            guard let self,
                  self.legacySourceSyncGeneration == scheduledGeneration else {
                return
            }
            synchronization()
        }
    }

    func configure(
        viewModel: PPUniversalCellViewModel,
        context objcContext: PPCellContext,
        layout objcLayout: PPManagerCellLayoutMode,
        discountStyle objcDiscountStyle: PPDiscountStyle,
        imageLoader: PPImageLoader?,
        hideTopBadge: Bool,
        showsSubtitle: Bool,
        forceShowsOwnerMenuButton: Bool,
        dataViewPresentation: Bool,
        usesCarePalette: Bool = false
    ) {
        self.usesCarePalette = usesCarePalette
        self.palette = usesCarePalette ? .petCare : defaultPalette
        let previousID = model.id
        updatePresentationHost(delegate)
        let isAdLike = PPUniversalCellSwiftUIBridge.isAdvertisementViewModel(viewModel)
        let isSuggestions = PPUniversalCellSwiftUIBridge.isSuggestionsSection(for: viewModel, delegate: self.delegate)
        let isSuggestionsAd = isSuggestions && isAdLike
        self.isSuggestionsAd = isSuggestionsAd
        self.isNearbyAdsSection = viewModel.ppSection.rawValue == Self.nearbyAdsPPSectionRawValue

        let resolvedLayout = Self.resolvedLayout(
            objcLayout,
            viewModel: viewModel,
            dataViewPresentation: dataViewPresentation,
            isSuggestionsAd: isSuggestionsAd
        )
        let horizontal = resolvedLayout.isHorizontal
        let resolvedContext = Self.cardContext(objcContext)
        let stableID = viewModel.modelID?.isEmpty == false
            ? viewModel.modelID!
            : "model-\(Unmanaged.passUnretained(viewModel).toOpaque())"

        let usesQuantity =
            PPUniversalCellSwiftUIBridge.usesQuantityControl(for: viewModel)
        let stock = usesQuantity
            ? PPUniversalCellSwiftUIBridge.stockLimit(for: viewModel)
            : nil
        let cartQuantity = usesQuantity
            ? PPUniversalCellSwiftUIBridge.cartQuantity(for: viewModel)
            : 0
        let supportsDiscount =
            PPUniversalCellSwiftUIBridge.showsDiscountPresentation(for: viewModel)
        let finalPrice = viewModel.finalPrice?.decimalValue ?? viewModel.price?.decimalValue
        let basePrice = viewModel.price?.decimalValue
        let originalPrice =
            supportsDiscount && basePrice != finalPrice ? basePrice : nil
        let subtitle = PPUniversalCellSwiftUIBridge.displaySubtitle(
            for: viewModel,
            context: objcContext,
            horizontalLayout: horizontal,
            dataViewPresenter: dataViewPresentation,
            showsSubtitle: showsSubtitle
        )
        let resolvedNovaDescription = isNovaPresentation
            ? PPUniversalCellSwiftUIBridge.descriptionText(for: viewModel)
            : nil
        self.novaDescriptionText = resolvedNovaDescription
        var resolvedSubtitle: String? = nil
        if isAdLike {
            let loc = viewModel.location.trimmingCharacters(in: .whitespacesAndNewlines)
            if !loc.isEmpty {
                resolvedSubtitle = loc
            } else {
                resolvedSubtitle = Self.localized("ad_no_location_placeholder", fallback: "Location not specified")
            }
        } else if isNovaPresentation && resolvedContext != .services {
            if let resolvedNovaDescription, !resolvedNovaDescription.isEmpty {
                resolvedSubtitle = resolvedNovaDescription
            } else if dataViewPresentation || showsSubtitle {
                resolvedSubtitle = subtitle
            }
        } else if dataViewPresentation || showsSubtitle {
            resolvedSubtitle = subtitle
        }
        let availabilityText = PPUniversalCellSwiftUIBridge.availabilityText(
            for: viewModel,
            context: objcContext,
            horizontalLayout: horizontal,
            dataViewPresenter: dataViewPresentation
        )
        let tone = Self.availabilityTone(
            PPUniversalCellSwiftUIBridge.availabilityTone(
                for: viewModel,
                context: objcContext
            )
        )

        let metadata = PPUniversalCellSwiftUIBridge.metadataText(for: viewModel)
        let metadataIcon =
            PPUniversalCellSwiftUIBridge.metadataSystemImage(for: viewModel)
        let reason = viewModel.isOwner && !viewModel.isPubliclyVisible && !hideTopBadge
            ? Self.localized("listing_hidden_badge", fallback: "Hidden")
            : nil

        var resolvedMetadata = isAdLike ? nil : metadata
        var resolvedMetadataIcon = isAdLike ? nil : metadataIcon

        if objcContext == .forServices {
            let trimmedRating = resolvedMetadata?.trimmingCharacters(
                in: .whitespacesAndNewlines
            )
            if trimmedRating?.isEmpty != false ||
               (Double(trimmedRating ?? "") ?? 0) <= 0 {
                resolvedMetadata = nil
                resolvedMetadataIcon = nil
            } else if resolvedMetadataIcon == nil ||
                      resolvedMetadataIcon!.isEmpty {
                resolvedMetadataIcon = "star.fill"
            }
        }

        let hasAvailabilityText = availabilityText?.isEmpty == false
        let hasMetadata = resolvedMetadata?.isEmpty == false

        let availability = (hasAvailabilityText || hasMetadata)
            ? PPUniversalAvailability(
                text: availabilityText ?? "",
                tone: tone,
                metaText: resolvedMetadata,
                metaSystemImage: resolvedMetadataIcon
            )
            : nil
        let gender = resolvedContext.isAdvertisement
            ? Self.cardGender(
                PPUniversalCellSwiftUIBridge
                    .advertisementGenderValue(for: viewModel)
            )
            : nil

        self.viewModel = viewModel
        self.context = resolvedContext
        self.layout = resolvedLayout
        self.discountStyle = objcDiscountStyle == .plain ? .inline : .badge
        self.imageLoader = imageLoader
        self.imagePlaceholder =
            viewModel.placeholder ?? UIImage(named: "PawPlaceholderCell")
        self.imageSignature = [
            stableID,
            viewModel.imageURL ?? "",
            viewModel.blurHash
        ].joined(separator: "|")
        self.favoriteCollection =
            PPUniversalCellSwiftUIBridge.favoritesCollection(for: objcContext)
        let showsLeadingAction = !viewModel.isOwner && viewModel.modelID?.isEmpty == false
        if resolvedContext == .savedForLater {
            self.showsSaveForLater = false
            self.showsFavorite = false
        } else {
            self.showsSaveForLater = false
            self.showsFavorite = showsLeadingAction
        }
        self.showsOwnerMenu =
            viewModel.isOwner && forceShowsOwnerMenuButton

        let imageURL = viewModel.imageURL.flatMap(URL.init(string:))
        let videoURL = viewModel.isVideoMedia
            ? viewModel.videoURL.flatMap(URL.init(string:))
            : nil
        let discountText = supportsDiscount && !viewModel.discountText.isEmpty
            ? viewModel.discountText
            : nil

        model = PPUniversalCardModel(
            id: stableID,
            title: viewModel.title,
            subtitle: resolvedSubtitle?.isEmpty == false ? resolvedSubtitle : nil,
            imageURL: imageURL,
            videoURL: videoURL,
            placeholderSystemImage: "pawprint.fill",
            price: resolvedContext == .adopt ? nil : finalPrice,
            originalPrice: resolvedContext == .adopt ? nil : originalPrice,
            priceText: resolvedContext == .adopt || viewModel.priceText.isEmpty
                ? nil
                : viewModel.priceText,
            currencyCode: viewModel.currencyCode.isEmpty
                ? "QAR"
                : viewModel.currencyCode,
            badgeText: nil,
            reasonText: reason,
            discountText: discountText,
            availability: availability,
            gender: gender,
            isFavorite: false,
            isOwner: viewModel.isOwner,
            isPubliclyVisible: viewModel.isPubliclyVisible,
            isSkeleton: viewModel.isSkeleton,
            quantity: cartQuantity,
            stock: stock,
            usesQuantityControl: usesQuantity,
            prefersContainedImage:
                PPUniversalCellSwiftUIBridge.prefersContainedImage(for: viewModel),
            preferredAspectRatio: {
                if viewModel.imageSize.width > 0 && viewModel.imageSize.height > 0 {
                    return viewModel.imageSize.height / viewModel.imageSize.width
                } else if viewModel.preferredAspectRatio > 0 {
                    return CGFloat(viewModel.preferredAspectRatio)
                } else {
                    return 0.82
                }
            }(),
            hasVariants: viewModel.hasVariants,
            variantInfoText: viewModel.variantInfoText,
            variantInfoIconName: viewModel.variantInfoIconName,
            requiresVariantSelection:
                PPUniversalCellSwiftUIBridge.requiresVariantSelection(
                    for: viewModel
                )
        )
        refreshSavedForLaterState()

        if stableID != previousID {
            resetTransientState(quantity: cartQuantity)
        } else {
            if !isOutOfStock && notifySucceeded { notifySucceeded = false }
            if !cartPhase.pending && quantity != cartQuantity { cartPhase = .idle }
            quantity = model.requiresVariantSelection
                ? max(0, cartQuantity)
                : min(max(0, cartQuantity), stock ?? Int.max)
        }

        if isAdLike && resolvedLayout == .pinterest {
            isEditingQuantity = false
        }
        isRightToLeft = PPUniversalCellSwiftUIBridge.isRightToLeft()
    }

    func resetForReuse() {
        collapseTask?.cancel()
        collapseTask = nil
        lastCardTapTimestamp = 0
        stopMediaPlayback()
        delegate = nil
        viewModel = nil
        imageLoader = nil
        imagePlaceholder = nil
        imageSignature = ""
        cardTap = nil
        quantityChange = nil
        cartCommit = nil
        favoriteGeneration &+= 1
        loadedFavoriteIdentity = ""
        favoriteStatus = nil
        favoriteBusy = false
        showsFavorite = false
        showsSaveForLater = false
        showsOwnerMenu = false
        isSavedForLater = false
        notifyRequestID = nil
        model = PPUniversalCardModel(
            id: "reusable-placeholder",
            title: "",
            isSkeleton: true
        )
        resetTransientState(quantity: 0)
        isNearbyAdsSection = false
        isSuggestionsAd = false
        isHomePresentation = false
        isNovaPresentation = false
        novaDescriptionText = nil
        usesCarePalette = false
        palette = defaultPalette
        showsOwnerRow = false
        isContextFocused = false
        uiReferences.imageView?.image = nil
    }

    func updatePresentationHost(_ delegate: PPUniversalCellDelegate?) {
        self.delegate = delegate
        let isHomeHost: Bool
        let isNovaHost: Bool
        if let delegate,
           let object = delegate as? NSObject {
            isHomeHost = NSClassFromString("PPHomeViewController").map { object.isKind(of: $0) } ?? false
            isNovaHost = NSClassFromString("PPNovaProductMessageCell").map { object.isKind(of: $0) } ?? false
        } else {
            isHomeHost = false
            isNovaHost = false
        }
        let nextIsHomePresentation = isHomePresentation || isHomeHost || isNovaHost
        if isNovaPresentation != isNovaHost {
            isNovaPresentation = isNovaHost
        }
        if isHomePresentation != nextIsHomePresentation {
            isHomePresentation = nextIsHomePresentation
        }
    }

    func refreshCartQuantity() {
        guard let viewModel, model.usesQuantityControl else {
            return
        }
        let refreshed =
            PPUniversalCellSwiftUIBridge.cartQuantity(for: viewModel)
        setQuantity(refreshed, animated: false)
    }

    func refreshSavedForLaterState() {
        let nextIsSaved: Bool
        guard showsSaveForLater,
              !model.isSkeleton,
              !model.id.isEmpty else {
            nextIsSaved = false
            if isSavedForLater != nextIsSaved {
                isSavedForLater = nextIsSaved
            }
            return
        }
        nextIsSaved =
            PPSaveForLaterManager.shared().isItemSaved(model.id)
        if isSavedForLater != nextIsSaved {
            isSavedForLater = nextIsSaved
        }
    }

    func refreshEnvironment() {
        isRightToLeft = PPUniversalCellSwiftUIBridge.isRightToLeft()
        objectWillChange.send()
    }

    func tapCard() {
        guard !model.isSkeleton else {
            return
        }
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastCardTapTimestamp > 0.35 else {
            return
        }
        lastCardTapTimestamp = now

        pp_performTapHaloBurst()
        if let cardTap {
            cardTap()
        } else if let viewModel {
            delegate?.ppUniversalCell_tapCard?(viewModel)
        } else {
            actions.onTap?(currentModel)
        }
    }

    func tapShare() {
        guard !model.isSkeleton else {
            return
        }
        if let viewModel {
            delegate?.ppUniversalCell_tapShare?(viewModel)
        } else {
            actions.onShare?(currentModel)
        }
    }

    var isFavoritesLibrary: Bool {
        delegateResponds(to: "PPUniversalCell_removeSavedFavorite:")
    }

    var favoriteDocumentID: String? {
        viewModel?.modelID ?? model.favoriteDocumentID
    }

    var favoriteIdentity: String {
        [PPUniversalCellSwiftUIBridge.favoriteUserID(), favoriteCollection, favoriteDocumentID ?? ""].joined(separator: "|")
    }

    var canShowFavorite: Bool {
        !model.isSkeleton && (isFavoritesLibrary || (!model.isOwner &&
            context != .savedForLater && (showsFavorite || (viewModel == nil && actions.onFavorite != nil))))
    }

    var isFavoriteSelected: Bool {
        isFavoritesLibrary || (viewModel == nil && model.favoriteDocumentID == nil
            ? model.isFavorite : (favoriteStatus == true && loadedFavoriteIdentity == favoriteIdentity))
    }

    func refreshFavorite(force: Bool = false, feed: Bool = false) {
        guard canShowFavorite, !isFavoritesLibrary, let itemID = favoriteDocumentID, !itemID.isEmpty else { return }
        let identity = favoriteIdentity
        if !force && loadedFavoriteIdentity == identity && (!feed || favoriteCollection == "favoritesAdoptPets") { return }
        if loadedFavoriteIdentity != identity {
            if favoriteBusy { favoriteBusy = false }
            if favoriteStatus != nil { favoriteStatus = nil }
        }
        loadedFavoriteIdentity = identity
        favoriteGeneration &+= 1
        let generation = favoriteGeneration
        let reply: (Bool, Bool) -> Void = { [weak self] known, saved in
            guard let self, self.favoriteGeneration == generation, self.favoriteIdentity == identity else { return }
            let next: Bool? = known ? saved : nil
            if self.favoriteStatus != next { self.favoriteStatus = next }
        }
        if feed {
            PPFeedFavoriteReads.shared.read(itemID: itemID, collection: favoriteCollection, force: force, reply: reply)
        } else {
            PPUniversalCellSwiftUIBridge.readFavorite(itemID: itemID, collection: favoriteCollection, completion: reply)
        }
    }

    func receiveFavoriteChange(_ note: Notification) {
        guard let info = note.userInfo,
              info["userID"] as? String == PPUniversalCellSwiftUIBridge.favoriteUserID(),
              info["collection"] as? String == favoriteCollection,
              info["itemID"] as? String == favoriteDocumentID,
              let saved = info["saved"] as? Bool else { return }
        favoriteGeneration &+= 1
        let identity = favoriteIdentity
        guard loadedFavoriteIdentity != identity || favoriteStatus != saved else { return }
        loadedFavoriteIdentity = identity
        favoriteStatus = saved
    }

    func tapFavorite() {
        guard canShowFavorite, !favoriteBusy else { return }
        if isFavoritesLibrary, let viewModel {
            delegate?.ppRemoveSavedFavorite?(viewModel)
            return
        }
        if let itemID = favoriteDocumentID, !itemID.isEmpty {
            let identity = favoriteIdentity
            favoriteGeneration &+= 1
            loadedFavoriteIdentity = identity
            favoriteBusy = true
            PPUniversalCellSwiftUIBridge.requestFavoriteChange(itemID: itemID, collection: favoriteCollection) { [weak self] changed, saved in
                guard let self, self.favoriteIdentity == identity else { return }
                self.favoriteBusy = false
                if changed {
                    if self.favoriteStatus != saved { self.favoriteStatus = saved }
                } else {
                    self.refreshFavorite(force: true)
                }
            }
            return
        }
        // Non-persistent previews retain their explicitly supplied action contract.
        guard let action = actions.onFavorite else { return }
        let id = model.id
        let saved = model.isFavorite
        PPAlertHelper.showConfirmation(in: nil,
            title: Self.localized(saved ? "myitems_orion_remove_title" : "universal_favorite_add_title", fallback: "Favorites"),
            subtitle: Self.localized(saved ? "myitems_orion_remove_message" : "universal_favorite_add_message", fallback: ""),
            confirmButton: Self.localized(saved ? "myitems_orion_remove" : "universal_favorite_add", fallback: "Confirm"),
            cancelButton: Self.localized("Cancel", fallback: "Cancel"),
            icon: UIImage(systemName: "heart"), confirmBlock: { [weak self] _, confirmed in
                guard confirmed, let self, self.model.id == id else { return }
                var next = self.model
                next.isFavorite = !saved
                self.model = next
                action(next, next.isFavorite)
            }, cancelBlock: nil)
    }

    func tapSaveForLater() {
        guard !model.isSkeleton, let viewModel else {
            return
        }
        delegate?.ppUniversalCell_tapSave?(forLater: viewModel)
        refreshSavedForLaterState()
    }

    func contextActions() -> [PPUniversalCardContextAction] {
        guard !model.isSkeleton, viewModel != nil || canShowFavorite else {
            return []
        }

        var items: [PPUniversalCardContextAction] = [
            PPUniversalCardContextAction(
                kind: .viewDetails,
                title: Self.localized(
                    "Details",
                    fallback: "Details"
                ),
                systemImage: "arrow.up.right.square"
            )
        ]

        if isFavoritesLibrary {
            items.append(PPUniversalCardContextAction(
                kind: .favorite,
                title: Self.localized("myitems_orion_remove", fallback: "Remove from favorites"),
                systemImage: "heart.slash",
                attributes: .destructive
            ))
        } else if canShowFavorite {
            items.append(PPUniversalCardContextAction(
                kind: .favorite,
                title: Self.localized("universal_favorite_manage", fallback: "Manage favorite"),
                systemImage: "heart"
            ))
        }

        if delegateResponds(to: "PPUniversalCell_tapShare:") {
            items.append(
                PPUniversalCardContextAction(
                    kind: .share,
                    title: Self.localized(
                        "Share",
                        fallback: "Share"
                    ),
                    systemImage: "square.and.arrow.up"
                )
            )
        }

        if model.usesQuantityControl &&
            (requiresVariantSelection || !isOutOfStock) &&
            delegateResponds(
                to: "PPUniversalCell_changeQuantity:quantity:"
            ) {
            items.append(
                PPUniversalCardContextAction(
                    kind: .addToCart,
                    title: Self.localized(
                        requiresVariantSelection
                            ? "universal_variant_choose_options"
                            : "addToCart",
                        fallback: requiresVariantSelection ? "Choose options" : "Add to cart"
                    ),
                    systemImage: requiresVariantSelection ? "slider.horizontal.3" : "cart.badge.plus"
                )
            )
        }

        if model.isOwner &&
            delegateResponds(
                to: "PPUniversalCell_tapVisibilityToggle:"
            ) {
            let hidesListing = model.isPubliclyVisible
            items.append(
                PPUniversalCardContextAction(
                    kind: .visibility,
                    title: Self.localized(
                        hidesListing
                            ? "listing_hide_action"
                            : "listing_show_action",
                        fallback: hidesListing ? "Hide" : "Show"
                    ),
                    systemImage: hidesListing ? "eye.slash" : "eye"
                )
            )
        }

        if isFavoritesLibrary { return items }

        if delegateResponds(to: "PPUniversalCell_tapSaveForLater:") {
            items.append(PPUniversalCardContextAction(
                kind: .saveForLater,
                title: Self.localized("saved_for_later", fallback: "Save for later"),
                systemImage: "bookmark"
            ))
        }

        if delegateResponds(to: "PPUniversalCell_tapReport:") {
            items.append(
            PPUniversalCardContextAction(
                kind: .report,
                title: Self.localized(
                    "report",
                    fallback: "Report"
                ),
                systemImage: "flag",
                attributes: .destructive
            )
            )
        }

        return items
    }

    func performContextAction(
        _ kind: PPUniversalCardContextActionKind,
        expectedServiceID: String? = nil
    ) {
        if let expectedServiceID {
            guard context == .services, model.id == expectedServiceID, !model.isSkeleton else { return }
        }
        PPUniversalHaptics.light()
        switch kind {
        case .viewDetails:
            tapCard()
        case .favorite:
            tapFavorite()
        case .share:
            tapShare()
        case .addToCart:
            handlePrimaryAction()
        case .visibility:
            tapVisibility()
        case .report:
            if let viewModel {
                delegate?.ppUniversalCell_tapReport?(viewModel)
            }
        case .saveForLater:
            if let viewModel {
                delegate?.ppUniversalCell_tapSave?(forLater: viewModel)
            }
        }
    }

    private func pp_performTapHaloBurst() {
        // Services acknowledge the press at the action surface, without an
        // additional image burst competing with the service's name.
        guard context != .services else { return }
        guard !UIAccessibility.isReduceMotionEnabled,
              let container = uiReferences.imageContainer,
              let haloLayer = uiReferences.tapHaloLayer else {
            return
        }

        let accent = UIColor(palette.primary)
        haloLayer.colors = [
            accent.withAlphaComponent(0.30).cgColor,
            accent.withAlphaComponent(0.10).cgColor,
            accent.withAlphaComponent(0.0).cgColor,
        ]

        let bounds = container.bounds
        let diameter = max(bounds.width, bounds.height) * 1.66
        let haloX = (bounds.width - diameter) * 0.5
        let haloY = bounds.height - (diameter * 0.74)
        haloLayer.frame = CGRect(x: haloX, y: haloY, width: diameter, height: diameter)
        haloLayer.cornerRadius = diameter * 0.5

        haloLayer.removeAnimation(forKey: "pp.universalCell.tapHalo")
        haloLayer.opacity = 0.0

        let opacityAnimation = CAKeyframeAnimation(keyPath: "opacity")
        opacityAnimation.values = [0.0, 0.42, 0.0]
        opacityAnimation.keyTimes = [0.0, 0.22, 1.0]

        let scaleAnimation = CABasicAnimation(keyPath: "transform.scale")
        scaleAnimation.fromValue = 0.72
        scaleAnimation.toValue = 1.18

        let group = CAAnimationGroup()
        group.animations = [opacityAnimation, scaleAnimation]
        group.duration = 0.40
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        group.isRemovedOnCompletion = true

        haloLayer.add(group, forKey: "pp.universalCell.tapHalo")
    }

    func tapEdit() {
        guard requireAuthentication(), let viewModel else {
            return
        }
        delegate?.ppUniversalCell_tapEdit?(viewModel)
    }

    func tapVisibility() {
        guard requireAuthentication(), let viewModel else {
            return
        }
        delegate?.ppUniversalCell_tapVisibilityToggle?(viewModel)
    }

    func tapDelete() {
        guard requireAuthentication(), let viewModel else {
            return
        }
        delegate?.ppUniversalCell_tapDelete?(viewModel)
    }

    func handlePrimaryAction() {
        guard !model.isSkeleton, !cartPhase.pending else { return }
        if context == .savedForLater {
            guard !isSavedForLaterActionBlocked, !isSavedForLaterMoveInFlight else { return }
            if let moveHandler = actions.onMoveToCart {
                moveHandler(model)
            } else if let viewModel = viewModel {
                delegate?.ppUniversalCell_tapMove?(toCart: viewModel)
            }
            return
        }
        if !model.usesQuantityControl {
            tapCard()
            return
        }
        guard requireAuthentication() else {
            return
        }
        if requiresVariantSelection {
            // A family card has no single sellable target. Committing a quantity
            // here would silently buy the family's default document, so the
            // customer resolves the variant first and the write happens against
            // that variant's own product document.
            presentVariantSelection()
            return
        }
        if isOutOfStock {
            registerStockNotification()
            return
        }
        if quantity > 0 {
            setStepperExpanded(true)
            restartCollapseTimer()
            return
        }
        commitQuantity(1)
    }

    func addFirstQuantityFromAnimatedControl() {
        guard quantity == 0, canIncreaseQuantity else { return }
        handlePrimaryAction()
    }

    func changeQuantity(by delta: Int) {
        guard quantity > 0, !cartPhase.pending, requireAuthentication() else { return }
        guard !requiresVariantSelection else {
            presentVariantSelection()
            return
        }
        guard delta == -1 || (delta == 1 && canIncreaseQuantity) else { return }
        commitQuantity(quantity + delta)
    }

    func cartVisibilityChanged(_ visible: Bool) {
        cartIsVisible = visible
        // Scrolling cancels feedback. The host still owns a pending write.
        if !visible && !cartPhase.pending && cartPhase != .idle { cartPhase = .idle }
    }

    func clearConfirmation(_ id: UUID) {
        if cartPhase == .confirmed(id) { cartPhase = .idle }
    }

    private func commitQuantity(_ target: Int) {
        guard !cartPhase.pending, !model.isSkeleton, model.usesQuantityControl,
              context != .savedForLater, !requiresVariantSelection,
              target >= 0, target <= (model.stock ?? 0) else { return }
        guard let viewModel else {
            // Value-only cards have no CartManager identity or result channel.
            if let change = actions.onQuantityChange {
                setQuantity(target, animated: false)
                change(currentModel, target)
            }
            return
        }
        let previous = quantity
        // A second visible copy of this product may have changed first.
        guard PPUniversalCellSwiftUIBridge.cartQuantity(for: viewModel) == previous else {
            refreshCartQuantity()
            return
        }
        let itemID = model.id
        let account = PPUniversalCellSwiftUIBridge.favoriteUserID()
        let pending = PPUniversalCartPhase.pending(UUID(), from: previous, to: target)
        let finish: PPUniversalCartCompletion = { [weak self] accepted, cancelled in
            Task { @MainActor [weak self] in
                guard let self, self.model.id == itemID, self.cartPhase == pending else { return }
                self.cartPhase = .idle
                self.refreshCartQuantity()
                guard !cancelled, self.cartIsVisible, !self.requiresVariantSelection,
                      !self.isOutOfStock, self.context != .savedForLater,
                      PPUniversalCellSwiftUIBridge.isUserLoggedIn(),
                      PPUniversalCellSwiftUIBridge.favoriteUserID() == account else { return }
                if accepted && self.quantity == target {
                    if previous == 0 {
                        self.cartPhase = .confirmed(UUID())
                    }
                } else if self.quantity == previous {
                    self.cartPhase = .failed
                    self.announceCartResult(previous == 0
                        ? "accessory_view_add_failure_announcement"
                        : "accessory_view_cart_quantity_update_failed")
                }
            }
        }

        // Home and marketplace also supply void forwarding closures. Select
        // exactly one writer, preferring the result-bearing host.
        if let cartCommit {
            cartPhase = pending
            cartCommit(target, finish)
        } else if let delegate, delegateResponds(to: "PPUniversalCell_commitQuantity:quantity:completion:") {
            cartPhase = pending
            delegate.ppCommitQuantity?(viewModel, quantity: target, completion: finish)
        } else {
            if let quantityChange {
                quantityChange(target)
            } else {
                delegate?.ppUniversalCell_changeQuantity?(viewModel, quantity: target)
            }
            // Legacy hosts cannot attest acceptance. Only mirror their cart.
            refreshCartQuantity()
        }
    }

    private func announceCartResult(_ key: String) {
        guard UIAccessibility.isVoiceOverRunning else { return }
        UIAccessibility.post(notification: .announcement, argument: PPAccessoryViewerL10n.text(key))
    }

    func setQuantity(_ proposedQuantity: Int, animated: Bool) {
        let clamped = model.requiresVariantSelection
            ? max(0, proposedQuantity)
            : min(max(0, proposedQuantity), model.stock ?? Int.max)
        guard clamped != quantity else { return }
        if !cartPhase.pending { cartPhase = .idle }
        let updates = {
            self.quantity = clamped
            if clamped == 0 { self.isEditingQuantity = false }
        }
        if animated && !UIAccessibility.isReduceMotionEnabled {
            withAnimation(.easeOut(duration: 0.16)) { updates() }
        } else {
            updates()
        }
    }

    func collapseStepper(animated: Bool) {
        collapseTask?.cancel()
        collapseTask = nil
        setStepperExpanded(false, animated: animated)
    }

    func collapseStepperAfterDisappearance() {
        guard isEditingQuantity else { return }
        collapseTask?.cancel()
        collapseTask = nil
        DispatchQueue.main.async { [weak self] in
            self?.setStepperExpanded(false, animated: false)
        }
    }

    func toggleVideo() {
        guard let url = model.videoURL else {
            return
        }
        if isVideoPlaying {
            player?.pause()
            isVideoPlaying = false
            return
        }

        if player == nil ||
            (player?.currentItem?.asset as? AVURLAsset)?.url != url {
            let item = AVPlayerItem(url: url)
            player = AVPlayer(playerItem: item)
            player?.isMuted = true
        }
        player?.play()
        isVideoPlaying = true
    }

    func tapVideo() {
        guard !model.isSkeleton, model.videoURL != nil else {
            return
        }

        if let viewModel, delegateResponds(to: "PPUniversalCell_tapVideo:") {
            stopMediaPlayback()
            delegate?.ppUniversalCell_tapVideo?(viewModel)
            return
        }

        if let viewModel, delegateResponds(to: "PPUniversalCell_tapCard:") {
            stopMediaPlayback()
            delegate?.ppUniversalCell_tapCard?(viewModel)
            return
        }

        if actions.onTap != nil {
            stopMediaPlayback()
            actions.onTap?(currentModel)
            return
        }

        toggleVideo()
    }

    func stopMediaPlayback() {
        player?.pause()
        player?.replaceCurrentItem(with: nil)
        player = nil
        isVideoPlaying = false
    }

    var isOutOfStock: Bool {
        // F-22: `model.stock == nil` means "ceiling unknown", not "in stock". The
        // previous `(model.stock ?? 0) <= 0` happened to fail *closed* here, and this
        // keeps that while making the intent explicit.
        guard model.usesQuantityControl else { return false }
        guard let stock = model.stock else { return true }
        return stock <= 0
    }

    var requiresVariantSelection: Bool {
        // Saved-for-later records already refer to an explicitly saved product;
        // their existing move/remove contract remains owned by that route.
        model.requiresVariantSelection && context != .savedForLater
    }

    private func presentVariantSelection() {
        guard variantSelection == nil else { return }
        guard let viewModel,
              let accessory = PPUniversalCellSwiftUIBridge.accessory(for: viewModel) else {
            tapCard()
            return
        }
        collapseStepper(animated: false)
        variantSelection = PPUniversalVariantSelection(accessory: accessory)
    }

    var canIncreaseQuantity: Bool {
        guard !requiresVariantSelection else { return false }
        // F-22: this failed *open* — `?? true` let a customer keep incrementing when
        // the ceiling was unknown. An unknown ceiling must not authorise more.
        //
        // Cards without a quantity control have no stock concept at all, so their
        // previous behaviour is preserved exactly rather than newly restricted.
        guard model.usesQuantityControl else { return true }
        guard let stock = model.stock else { return false }
        return quantity < stock
    }

    private func delegateResponds(to selectorName: String) -> Bool {
        guard let object = delegate else {
            return false
        }
        return object.responds(to: NSSelectorFromString(selectorName))
    }

    var currentModel: PPUniversalCardModel {
        var copy = model
        copy.quantity = quantity
        return copy
    }

    private func registerStockNotification() {
        guard !isNotifyInFlight, !notifySucceeded,
              viewModel != nil || actions.onNotifyWhenAvailable != nil else { return }
        let request = UUID()
        let account = PPUniversalCellSwiftUIBridge.favoriteUserID()
        notifyRequestID = request
        isNotifyInFlight = true
        let finish: (Bool) -> Void = { [weak self] succeeded in
            Task { @MainActor [weak self] in
                guard let self, self.notifyRequestID == request else { return }
                self.notifyRequestID = nil
                self.isNotifyInFlight = false
                self.notifySucceeded = succeeded && self.isOutOfStock &&
                    PPUniversalCellSwiftUIBridge.favoriteUserID() == account
            }
        }
        if let viewModel {
            PPUniversalCellSwiftUIBridge.registerStockNotification(for: viewModel, completion: finish)
        } else if let notify = actions.onNotifyWhenAvailable {
            let snapshot = currentModel
            Task { @MainActor in finish(await notify(snapshot)) }
        }
    }

    private func requireAuthentication() -> Bool {
        guard viewModel != nil else {
            return true
        }
        guard PPUniversalCellSwiftUIBridge.isUserLoggedIn() else {
            PPUniversalCellSwiftUIBridge.showLoginPrompt()
            return false
        }
        return true
    }

    private func restartCollapseTimer() {
        collapseTask?.cancel()
        collapseTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 3_500_000_000)
            guard !Task.isCancelled else {
                return
            }
            self?.setStepperExpanded(false)
        }
    }

    private func setStepperExpanded(
        _ expanded: Bool,
        animated: Bool = true
    ) {
        guard isEditingQuantity != expanded else { return }
        let updates = {
            self.isEditingQuantity = expanded
        }
        if animated {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                updates()
            }
        } else {
            updates()
        }
    }

    private func resetTransientState(quantity: Int) {
        variantSelection = nil
        cartPhase = .idle
        collapseTask?.cancel()
        collapseTask = nil
        stopMediaPlayback()
        self.quantity = max(0, quantity)
        isEditingQuantity = false
        isNotifyInFlight = false
        notifySucceeded = false
        savedForLaterPendingOperation = nil
        isSavedForLaterActionBlocked = false
        notifyRequestID = nil
    }

    private static func resolvedLayout(
        _ layout: PPManagerCellLayoutMode,
        viewModel: PPUniversalCellViewModel,
        dataViewPresentation: Bool,
        isSuggestionsAd: Bool = false
    ) -> PPUniversalCardLayout {
        if isSuggestionsAd {
            return .market
        }
        if layout.rawValue == 9_001 {
            return dataViewPresentation ? .focus : .market
        }
        if layout == .cellLayoutModeHorizontalRow && !dataViewPresentation {
            if PPUniversalCellSwiftUIBridge.isAccessoryViewModel(viewModel) {
                return .market
            }
            if PPUniversalCellSwiftUIBridge.isServiceLike(viewModel) {
                return .market
            }
            if PPUniversalCellSwiftUIBridge.isAdvertisementViewModel(viewModel) {
                return .market
            }
        }

        switch layout {
        case .cellLayoutModePinterest:
            return dataViewPresentation ? .pinterest : .market
        case .cellLayoutModeFullWidth:
            return .fullWidth
        case .cellLayoutModeHorizontalRow:
            return .horizontalRow
        case .cellLayoutModeVertical:
            return dataViewPresentation ? .vertical : .market
        case .cellLayoutModeMarket:
            return .market
        default:
            return .market
        }
    }

    private static func cardContext(
        _ context: PPCellContext
    ) -> PPUniversalCardContext {
        switch context {
        case .forAds:
            return .ads
        case .forHomeAds:
            return .homeAds
        case .forMarket:
            return .market
        case .forContextAccessory:
            return .accessory
        case .forFood:
            return .food
        case .forServices:
            return .services
        case .forVets:
            return .vets
        case .forAdopt:
            return .adopt
        case .forSavedForLater:
            return .savedForLater
        default:
            return .market
        }
    }

    private static func availabilityTone(
        _ tone: PPUniversalAvailabilityTone
    ) -> PPUniversalAvailability.Tone {
        switch tone.rawValue {
        case 1:
            return .available
        case 2:
            return .limited
        case 3:
            return .unavailable
        case 4:
            return .used
        default:
            return .neutral
        }
    }

    private static func cardGender(
        _ value: String?
    ) -> PPUniversalCardGender? {
        guard let value else {
            return nil
        }
        return PPUniversalCardGender(rawValue: value)
    }

    static func localized(_ key: String, fallback: String) -> String {
        PPUniversalCellSwiftUIBridge.localizedString(
            forKey: key,
            fallback: fallback
        )
    }
}

// MARK: - Services · Service Window

/// A display projection only. The universal store and its delegate retain all
/// navigation, authentication, ownership and persistence responsibilities.
@available(iOS 16.0, *)
private struct PPUniversalServiceNote {
    let id: String
    let title: String
    let category: String
    let description: String
    let price: String
    let availability: String
    let availabilitySymbol: String
    let isAvailable: Bool
    let symbol: String
    let rating: String?
    let reviews: String
    let reviewAccessibility: String
    let ownerID: String

    private static let formatterLock = NSLock()
    private static let currencyFormatters: NSCache<NSString, NumberFormatter> = {
        let cache = NSCache<NSString, NumberFormatter>()
        cache.countLimit = 24
        return cache
    }()
    private static let decimalFormatters: NSCache<NSString, NumberFormatter> = {
        let cache = NSCache<NSString, NumberFormatter>()
        cache.countLimit = 12
        return cache
    }()

    private static func formatCurrency(
        _ number: NSNumber,
        locale: Locale,
        currencyCode: String
    ) -> String? {
        formatterLock.lock()
        defer { formatterLock.unlock() }
        let key = "\(locale.identifier)|\(currencyCode)" as NSString
        let formatter: NumberFormatter
        if let cached = currencyFormatters.object(forKey: key) {
            formatter = cached
        } else {
            let created = NumberFormatter()
            created.locale = locale
            created.numberStyle = .currency
            created.currencyCode = currencyCode
            created.minimumFractionDigits = 2
            created.maximumFractionDigits = 2
            currencyFormatters.setObject(created, forKey: key)
            formatter = created
        }
        return formatter.string(from: number)
    }

    private static func formatDecimal(
        _ number: NSNumber,
        locale: Locale,
        fractionDigits: Int
    ) -> String? {
        formatterLock.lock()
        defer { formatterLock.unlock() }
        let key = "\(locale.identifier)|\(fractionDigits)" as NSString
        let formatter: NumberFormatter
        if let cached = decimalFormatters.object(forKey: key) {
            formatter = cached
        } else {
            let created = NumberFormatter()
            created.locale = locale
            created.numberStyle = .decimal
            created.minimumFractionDigits = fractionDigits
            created.maximumFractionDigits = fractionDigits
            decimalFormatters.setObject(created, forKey: key)
            formatter = created
        }
        return formatter.string(from: number)
    }

    private static func parseDecimal(
        _ string: String,
        locale: Locale
    ) -> Double? {
        guard !string.isEmpty else { return nil }
        if let fast = Double(string) { return fast }
        formatterLock.lock()
        defer { formatterLock.unlock() }
        let key = "\(locale.identifier)|parse" as NSString
        let formatter: NumberFormatter
        if let cached = decimalFormatters.object(forKey: key) {
            formatter = cached
        } else {
            let created = NumberFormatter()
            created.locale = locale
            created.numberStyle = .decimal
            decimalFormatters.setObject(created, forKey: key)
            formatter = created
        }
        return formatter.number(from: string)?.doubleValue
    }

    init(model: PPUniversalCardModel, service: ServiceModel?, isRightToLeft: Bool) {
        id = model.id
        let locale = Locale(identifier: isRightToLeft ? "ar_QA" : "en_QA")
        let cleanTitle = Self.clean(model.title)
        title = cleanTitle.isEmpty ? Self.text("service_view_default_title") : cleanTitle
        let rawCategory = Self.clean(service?.category)
        category = rawCategory.isEmpty
            ? Self.clean(service?.localizedTypeName() ?? Self.text("services"))
            : rawCategory
        description = Self.clean(service?.desc ?? model.subtitle)
        symbol = service?.type == .grooming ? "scissors" : "pawprint"
        ownerID = Self.clean(service?.serviceOwnerID)

        let priceNumber: NSNumber? = service.map { NSNumber(value: $0.price) }
            ?? model.price.map { NSDecimalNumber(decimal: $0) }
        let currencyCode = Self.currencyCode(service?.currency ?? model.currencyCode)
        if let priceNumber, priceNumber.doubleValue.isFinite, priceNumber.doubleValue >= 0,
           let currencyCode {
            price = Self.formatCurrency(priceNumber, locale: locale, currencyCode: currencyCode)
                ?? Self.text("service_cell_price_unavailable")
        } else {
            let legacyPrice = Self.clean(model.priceText)
            price = priceNumber == nil && !legacyPrice.isEmpty
                ? legacyPrice : Self.text("service_cell_price_unavailable")
        }

        isAvailable = service?.isLive() ?? (model.availability?.tone == .available)
        availability = service != nil
            ? Self.text(isAvailable ? "Serv_Available" : "Serv_Unavailable")
            : Self.clean(model.availability?.text)
        if service != nil {
            availabilitySymbol = isAvailable ? "checkmark.circle" : "pause.circle"
        } else {
            switch model.availability?.tone {
            case .available: availabilitySymbol = "checkmark.circle"
            case .limited: availabilitySymbol = "clock"
            case .unavailable: availabilitySymbol = "pause.circle"
            default: availabilitySymbol = "info.circle"
            }
        }

        let value = service?.ratingValue?.doubleValue ?? 0
        let count = max(0, service?.reviewCount ?? 0)
        if value.isFinite, (1...5).contains(value), count > 0 {
            let valueText = Self.formatDecimal(NSNumber(value: value), locale: locale, fractionDigits: 1) ?? ""
            let countText = Self.formatDecimal(NSNumber(value: count), locale: locale, fractionDigits: 0) ?? ""
            rating = valueText
            reviews = count == 1 ? Self.text("service_cell_one_review")
                : String(format: Self.text("service_cell_review_count"), locale: locale, countText)
            reviewAccessibility = [
                String(format: Self.text("service_note_rating_format"), locale: locale, valueText),
                reviews
            ].joined(separator: ", ")
        } else if service == nil {
            // The public card API can provide a rating without a review count.
            // Preserve that number without inventing an aggregate or claiming
            // that missing metadata means there are no reviews.
            let metadata = Self.clean(model.availability?.metaText)
            let metadataValue = Self.parseDecimal(metadata, locale: locale)
            if model.availability?.metaSystemImage?.hasPrefix("star") == true,
               let metadataValue, metadataValue.isFinite, (1...5).contains(metadataValue) {
                rating = Self.formatDecimal(NSNumber(value: metadataValue), locale: locale, fractionDigits: 1)
            } else {
                rating = nil
            }
            let details = Self.text("service_cell_review_details")
            reviews = details
            if let rating {
                reviewAccessibility = String(format: Self.text("service_note_rating_format"), locale: locale, rating)
                    + ", " + details
            } else {
                reviewAccessibility = details
            }
        } else if count > 0 {
            let countText = Self.formatDecimal(NSNumber(value: count), locale: locale, fractionDigits: 0) ?? ""
            rating = nil
            reviews = count == 1 ? Self.text("service_cell_one_review")
                : String(format: Self.text("service_cell_review_count"), locale: locale, countText)
            reviewAccessibility = reviews
        } else {
            rating = nil
            reviews = Self.text("service_view_no_reviews")
            reviewAccessibility = reviews
        }
    }

    static func text(_ key: String) -> String {
        Language.get(key, alter: "") ?? ""
    }

    static func clean(_ value: String?) -> String {
        (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func currencyCode(_ value: String) -> String? {
        let raw = clean(value).uppercased()
        if raw.isEmpty { return "QAR" }
        if raw.utf8.count == 3 && raw.utf8.allSatisfy({ (65...90).contains($0) }) { return raw }
        // Preserve the legacy aliases already supported by UniversalCell.
        if raw.contains("QAR") || raw.contains("RIAL") || raw.contains("ر.ق") || raw.contains("ريال") { return "QAR" }
        if raw.contains("EGP") || raw.contains("POUND") || raw.contains("ج.م") || raw.contains("جنيه") { return "EGP" }
        if raw.contains("SAR") || raw.contains("ر.س") { return "SAR" }
        if raw.contains("AED") || raw.contains("د.إ") { return "AED" }
        // An unrecognized unit must never silently become a Qatari price.
        return nil
    }
}

@available(iOS 16.0, *)
private struct PPUniversalServiceCard: View {
    @ObservedObject var store: PPUniversalCardStore
    let ownerName: String?
    let ownerAvatarURL: String?
    let ownerRating: Double
    var isMeasuring = false

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale
    @Environment(\.isHomeFeedShelf) private var isHomeFeedShelf
    @Environment(\.isHomeDiscoverServicesShelf) private var isHomeDiscoverServicesShelf
    @Environment(\.homeDiscoverServiceCardWidth) private var homeDiscoverServiceCardWidth
    private var fullWidthServiceMedia: Bool { isHomeFeedShelf && isHomeDiscoverServicesShelf }
    private var expanded: Bool { store.layout == .focus }
    private var showsDescription: Bool { expanded || store.layout == .fullWidth || store.isNovaPresentation }
    private var compact: Bool { store.layout == .horizontalRow }
    private var service: ServiceModel? { store.viewModel?.modelObject as? ServiceModel }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: PPUniversalCardMetrics.cornerRadius, style: .continuous) }
    private var showsFavorite: Bool {
        store.canShowFavorite
    }

    var body: some View {
        let note = PPUniversalServiceNote(model: store.model, service: service, isRightToLeft: store.isRightToLeft)
        Group {
            if store.model.isSkeleton {
                loadingFolio
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    if store.showsOwnerRow, let ownerName {
                        providerPreview(name: ownerName, note: note)
                    }
                    Group {
                        if fullWidthServiceMedia {
                            // Home is an intrinsic-height horizontal shelf. No
                            // alternate layout or nested vertical scroll view
                            // should be selected during remeasurement.
                            openSurface(note).fixedSize(horizontal: false, vertical: true)
                        } else {
                            ViewThatFits(in: .vertical) {
                                openSurface(note).fixedSize(horizontal: false, vertical: true)
                                openSurface(note, condensed: true).fixedSize(horizontal: false, vertical: true)
                                if !isMeasuring {
                                    // Bounded non-Home hosts keep their compact fallback.
                                    ScrollView(.vertical) {
                                        openSurface(note, condensed: true)
                                    }
                                }
                            }
                        }
                    }
                    .layoutPriority(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.ppForeground, in: shape)
                .overlay {
                    if isHomeFeedShelf && !store.isSelected && !store.isContextFocused && contrast != .increased {
                        shape.strokeBorder(
                            HomeVisualTokens.cardBorder(colorScheme: colorScheme, contrast: contrast),
                            lineWidth: HomeVisualTokens.cardBorderWidth(contrast: contrast)
                        )
                    } else {
                        shape.strokeBorder(
                            contrast == .increased ? Color.ppTextPrimary
                                : (store.isSelected || store.isContextFocused ? Color.ppBrandPrimary : Color.ppSeparator),
                            lineWidth: contrast == .increased || store.isSelected ? 1.5 : 0.75
                        )
                    }
                }
                .accessibilityElement(children: .contain)
            }
        }
        .modifier(PPUniversalServiceEntrance(isReady: !store.model.isSkeleton, isMeasuring: isMeasuring))
        .environment(\.layoutDirection, store.isRightToLeft ? .rightToLeft : .leftToRight)
        .environment(\.locale, Locale(identifier: store.isRightToLeft ? "ar_QA" : "en_QA"))
        .multilineTextAlignment(.leading)
        .accessibilityIdentifier("pp.universal.service.\(store.model.id)")
        .sheet(isPresented: $store.isVideoPlaying, onDismiss: { store.stopMediaPlayback() }) {
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    Button(PPUniversalServiceNote.text("Close")) { store.stopMediaPlayback() }
                        .font(HomeFont.bold(16)).frame(minWidth: 44, minHeight: 44)
                }
                .padding(.horizontal, 16)
                if let player = store.player { VideoPlayer(player: player) }
            }
        }
        .onDisappear { store.stopMediaPlayback() }
    }

    private func openSurface(_ note: PPUniversalServiceNote, condensed: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                perform(note) {
                    PPUniversalHaptics.light()
                    store.tapCard()
                }
            } label: {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 2) {
                        category(note)
                        title(note, condensed: condensed)
                    }
                    .padding(.horizontal, condensed ? PPSpace.sm : PPSpace.base)
                    .padding(.vertical, PPSpace.sm)
                    artwork(note, condensed: condensed)
                        .padding(.horizontal, PPUniversalCardMetrics.serviceMediaHorizontalInset)
                        .padding(.bottom, PPSpace.xs)
                    VStack(alignment: .leading, spacing: condensed ? PPSpace.xs : PPSpace.sm) {
                        VStack(alignment: .leading, spacing: condensed ? PPSpace.xs : PPSpace.sm) {
                            if showsDescription, (!condensed || store.isNovaPresentation), !note.description.isEmpty, note.description != note.title {
                                Text(note.description)
                                    .font(HomeFont.regular(store.isNovaPresentation ? 12 : 14))
                                    .foregroundStyle(Color.ppTextSecondary)
                                    .lineLimit(store.isNovaPresentation ? 2 : (typeSize.isAccessibilitySize ? nil : 2))
                                    .truncationMode(.tail)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            reviewSummary(note)
                            terms(note)
                            if let reason = store.model.reasonText, !reason.isEmpty {
                                Label(reason, systemImage: store.model.isOwner && !store.model.isPubliclyVisible ? "eye.slash" : "info.circle")
                                    .font(HomeFont.medium(12))
                                    .foregroundStyle(Color.ppTextSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            if let badge = store.model.badgeText, !badge.isEmpty, badge != note.category {
                                Text(badge)
                                    .font(HomeFont.medium(12))
                                    .foregroundStyle(Color.ppAccentText)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .homeProductInformationRegion(.identity, enabled: isHomeFeedShelf && !isMeasuring)
                        Spacer(minLength: 0)
                        HStack(alignment: .center, spacing: PPSpace.sm) {
                            Text(PPUniversalServiceNote.text("service_cell_explore"))
                                .font(HomeFont.bold(14))
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                            Image(systemName: "arrow.forward")
                                .font(.system(size: 13, weight: .semibold))
                                .frame(width: 24, height: 28)
                                .accessibilityHidden(true)
                        }
                        .foregroundStyle(Color.ppAccentText)
                        .frame(minHeight: condensed ? 36 : 42)
                        .padding(.top, 2)
                        .overlay(alignment: .top) {
                            Rectangle().fill(Color.ppSeparator).frame(height: 0.5)
                        }
                    }
                    .padding(.horizontal, condensed ? PPSpace.sm : PPSpace.base)
                    .padding(.top, 2)
                    .padding(.bottom, condensed ? PPSpace.xs : PPSpace.sm)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(shape)
            }
            .buttonStyle(PPUniversalServicePressStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel([note.category, note.title, showsDescription ? note.description : "", note.price,
                                 note.availability, note.reviewAccessibility, store.model.reasonText ?? "",
                                 store.model.badgeText == note.category ? "" : (store.model.badgeText ?? "")]
                .filter { !$0.isEmpty }.joined(separator: ", "))
            .accessibilityHint(PPUniversalServiceNote.text("service_note_open_hint"))
            .accessibilityIdentifier("pp.universal.service.open.\(store.model.id)")

            // Siblings, never buttons nested in the open-service Button. The
            // solid surface keeps their contrast independent of the photograph.
            actionControls(note)
                .background(Color.ppSurfaceRaised, in: RoundedRectangle(cornerRadius: PPUniversalCardMetrics.utilityCornerRadius, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: PPUniversalCardMetrics.utilityCornerRadius, style: .continuous).strokeBorder(contrast == .increased ? Color.ppTextPrimary : Color.ppSeparator,
                                           lineWidth: contrast == .increased ? 1 : 0.5)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.horizontal, PPSpace.sm)
                .padding(.bottom, PPSpace.sm)
        }
    }

    private func category(_ note: PPUniversalServiceNote) -> some View {
        Label {
            Text(note.category).font(HomeFont.bold(12))
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: note.symbol).font(.system(size: 12, weight: .medium))
                .accessibilityHidden(true)
        }
        .foregroundStyle(Color.ppAccentText)
    }

    private func title(_ note: PPUniversalServiceNote, condensed: Bool = false) -> some View {
        Text(note.title)
            .font(HomeFont.bold(expanded ? 26 : (condensed ? 17 : 20)))
            .foregroundStyle(Color.ppTextPrimary)
            .lineLimit(typeSize.isAccessibilitySize || expanded ? nil : (fullWidthServiceMedia ? 1 : 2))
            .truncationMode(.tail)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func terms(_ note: PPUniversalServiceNote) -> some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: PPSpace.xs) {
                price(note)
                availability(note)
            }
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: PPSpace.md) {
                    price(note).fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 0)
                    availability(note).fixedSize(horizontal: true, vertical: false)
                }
                VStack(alignment: .leading, spacing: PPSpace.xs) {
                    price(note)
                    availability(note)
                }
            }
        }
    }

    private func price(_ note: PPUniversalServiceNote) -> some View {
        Text(note.price)
            .font(HomeFont.bold(18)).foregroundStyle(Color.ppTextPrimary)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func availability(_ note: PPUniversalServiceNote) -> some View {
        if !note.availability.isEmpty {
            Label(note.availability, systemImage: note.availabilitySymbol)
                .font(HomeFont.medium(12))
                .foregroundStyle(Color.ppTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var validImageURL: URL? {
        guard let url = store.model.imageURL,
              ["https", "http"].contains(url.scheme?.lowercased() ?? ""),
              !(url.host ?? "").isEmpty, url.user == nil, url.password == nil else { return nil }
        return url
    }

    private func serviceArtworkSignature(symbol: String, size: CGSize) -> String {
        let widthStr = String(Int(ceil(size.width)))
        let heightStr = String(Int(ceil(size.height)))
        let scaleStr = String(describing: displayScale)
        let rtlStr = String(store.isRightToLeft)
        let darkStr = String(colorScheme == .dark)
        let contrastStr = String(contrast == .increased)
        let urlStr = validImageURL?.absoluteString ?? ""
        return "\(store.imageSignature)|\(urlStr)|\(symbol)|\(widthStr)|\(heightStr)|\(scaleStr)|\(rtlStr)|\(darkStr)|\(contrastStr)"
    }

    private func serviceArtworkPlaceholder(symbol: String, size: CGSize) -> UIImage? {
        PPUniversalServiceArtworkPlaceholder.image(
            symbol: symbol,
            size: size,
            displayScale: displayScale,
            isRightToLeft: store.isRightToLeft,
            dark: colorScheme == .dark,
            highContrast: contrast == .increased
        )
    }

    @ViewBuilder
    private func serviceArtworkRepresentable(symbol: String, size: CGSize) -> some View {
        let signature = serviceArtworkSignature(symbol: symbol, size: size)
        let imageURL = validImageURL?.absoluteString
        let placeholder = serviceArtworkPlaceholder(symbol: symbol, size: size)
        PPUniversalImageRepresentable(
            references: store.uiReferences,
            signature: signature,
            homeServiceImageIdentity: isHomeFeedShelf && store.imageLoader == nil && imageURL != nil
                ? store.imageSignature : nil,
            imageURL: imageURL,
            cacheKey: store.model.id,
            placeholder: placeholder,
            placeholderSystemImage: symbol,
            topCornerRadius: PPUniversalCardMetrics.serviceMediaCornerRadius,
            bottomCornerRadius: PPUniversalCardMetrics.serviceMediaCornerRadius,
            usesAspectFitContainment: false,
            contained: false,
            fillsEmptyAreaWithImageBackground: false,
            focusesPetFace: false,
            imageLoader: store.imageLoader
        )
    }

    @ViewBuilder
    private func serviceArtworkBody(note: PPUniversalServiceNote, size: CGSize) -> some View {
        if !isMeasuring {
            if let image = store.viewModel?.image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size.width, height: size.height)
                    .clipped()
            } else {
                serviceArtworkRepresentable(symbol: note.symbol, size: size)
                    .frame(width: size.width, height: size.height)
                    .clipped()
            }
        }
    }

    private func artwork(_ note: PPUniversalServiceNote, condensed: Bool) -> some View {
        let height: CGFloat = condensed || compact ? 76 : (expanded || showsDescription ? 164 : 116)
        return Color.ppSurfaceElevated
            .overlay {
                GeometryReader { geometry in
                    serviceArtworkBody(note: note, size: geometry.size)
                }
            }
            .homeDiscoverServiceMediaFrame(fullWidth: fullWidthServiceMedia,
                                           cardWidth: homeDiscoverServiceCardWidth,
                                           defaultHeight: height)
            .clipShape(PPUniversalMediaRoundedShape(
                topRadius: PPUniversalCardMetrics.serviceMediaCornerRadius,
                bottomRadius: PPUniversalCardMetrics.serviceMediaCornerRadius
            ))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func reviewSummary(_ note: PPUniversalServiceNote) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: PPSpace.sm) {
                if let rating = note.rating {
                    Label(rating, systemImage: "star.fill")
                        .font(HomeFont.bold(13)).foregroundStyle(Color.ppTextPrimary)
                        .fixedSize()
                }
                Text(note.reviews).font(HomeFont.regular(12))
                    .foregroundStyle(Color.ppTextSecondary)
                    .fixedSize(horizontal: true, vertical: false)
            }
            VStack(alignment: .leading, spacing: PPSpace.xxs) {
                if let rating = note.rating {
                    Label(rating, systemImage: "star.fill")
                        .font(HomeFont.bold(13)).foregroundStyle(Color.ppTextPrimary)
                }
                Text(note.reviews).font(HomeFont.regular(12))
                    .foregroundStyle(Color.ppTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(note.reviewAccessibility)
    }

    private func actionControls(_ note: PPUniversalServiceNote) -> some View {
        HStack(spacing: 4) {
            if showsFavorite { favoriteControl(note) }
            Menu {
                Button { perform(note) { store.tapCard() } } label: {
                    Label(PPUniversalServiceNote.text("Details"), systemImage: "arrow.up.right.square")
                }
                ForEach(store.contextActions().filter {
                    $0.kind != .viewDetails && $0.kind != .favorite &&
                        ($0.kind != .visibility || !store.showsOwnerMenu)
                }) { action in
                    Button(role: action.attributes.contains(.destructive) ? .destructive : nil) {
                        store.performContextAction(action.kind, expectedServiceID: note.id)
                    } label: {
                        Label(action.title, systemImage: action.systemImage)
                    }
                }
                if store.viewModel == nil, store.actions.onShare != nil {
                    Button { perform(note) { store.tapShare() } } label: {
                        Label(PPUniversalServiceNote.text("Share"), systemImage: "square.and.arrow.up")
                    }
                }
                if store.showsOwnerMenu {
                    Button { perform(note) { store.tapEdit() } } label: {
                        Label(PPUniversalServiceNote.text("Edit"), systemImage: "square.and.pencil")
                    }
                    Button { perform(note) { store.tapVisibility() } } label: {
                        Label(PPUniversalServiceNote.text(store.model.isPubliclyVisible
                            ? "listing_hide_action" : "listing_show_action"),
                              systemImage: store.model.isPubliclyVisible ? "eye.slash" : "eye")
                    }
                    .disabled(store.delegate?.responds(to:
                        #selector(PPUniversalCellDelegate.ppUniversalCell_tapVisibilityToggle(_:))) != true)
                    Button(role: .destructive) { perform(note) { store.tapDelete() } } label: {
                        Label(PPUniversalServiceNote.text("Delete"), systemImage: "trash")
                    }
                }
                if !store.model.isOwner, !note.ownerID.isEmpty, note.isAvailable,
                   store.delegate?.responds(to: #selector(PPUniversalCellDelegate.ppUniversalCell_tapChat(_:))) == true {
                    Button { perform(note) { messageProvider() } } label: {
                        Label(PPUniversalServiceNote.text("service_note_message_provider"),
                              systemImage: "bubble.left.and.bubble.right")
                    }
                }
                if store.model.videoURL != nil {
                    Button { perform(note) { store.tapVideo() } } label: {
                        Label(PPUniversalServiceNote.text("service_cell_watch_video"), systemImage: "play.circle")
                    }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color.ppTextPrimary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(String(format: PPUniversalServiceNote.text("service_note_actions_format"), note.title))
            .accessibilityIdentifier("pp.universal.service.actions.\(store.model.id)")
        }
    }

    @ViewBuilder
    private func favoriteControl(_ note: PPUniversalServiceNote) -> some View {
        if isMeasuring {
            Color.clear.frame(width: 44, height: 44)
        } else {
            let selected = store.isFavoriteSelected
            Button { perform(note) { store.tapFavorite() } } label: {
                Image(systemName: selected ? "heart.fill" : "heart")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(selected ? Color.ppBrandPrimary : Color.ppTextSecondary)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(PPUniversalServicePressStyle())
            .disabled(store.favoriteBusy)
            .accessibilityLabel(PPUniversalCardStore.localized(
                selected ? "myitems_orion_remove" : "universal_favorite_add",
                fallback: selected ? "Remove from favorites" : "Add to favorites"))
        }
    }

    private func providerPreview(name: String, note: PPUniversalServiceNote) -> some View {
        HStack(alignment: .center, spacing: 10) {
            if let avatar = ownerAvatarURL, let url = URL(string: avatar) {
                AppRemoteImage(url: url, cacheKey: note.ownerID,
                               displaySize: CGSize(width: 32, height: 32), contentMode: .fill,
                               showsRetryAction: false) {
                    PPPeekabooAvatar(name: name)
                } failurePlaceholder: {
                    ZStack {
                        Color.ppSurfaceRaised
                        Text(PPPeekabooPolicy.avatarInitial(for: name))
                            .font(HomeFont.bold(13))
                            .foregroundStyle(Color.ppTextSecondary)
                    }
                }
                .frame(width: 32, height: 32).clipShape(Circle()).accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(HomeFont.bold(14)).foregroundStyle(Color.ppTextPrimary)
                if ownerRating.isFinite, (1...5).contains(ownerRating) {
                    Text(ownerRating, format: .number.precision(.fractionLength(1)))
                        .font(HomeFont.regular(12)).foregroundStyle(Color.ppTextSecondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if !store.model.isOwner,
               store.delegate?.responds(to: #selector(PPUniversalCellDelegate.ppUniversalCell_tapChat(_:))) == true {
                Button { perform(note) { messageProvider() } } label: {
                    Image(systemName: "bubble.left.and.bubble.right")
                        .font(.system(size: 16, weight: .medium))
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(PPUniversalServicePressStyle())
                .foregroundStyle(Color.ppAccentText)
                .accessibilityLabel(PPUniversalServiceNote.text("service_note_message_provider"))
            }
        }
        .padding(.leading, 16).padding(.trailing, 8).padding(.top, 8)
    }

    private func messageProvider() {
        guard let viewModel = store.viewModel else { return }
        PPUniversalHaptics.light()
        store.delegate?.ppUniversalCell_tapChat?(viewModel)
    }

    private func perform(_ note: PPUniversalServiceNote, action: () -> Void) {
        // A menu can outlive the record in a reused cell. Keep every service
        // intent attached to the service that was actually presented.
        guard store.context == .services, store.model.id == note.id, !store.model.isSkeleton else { return }
        action()
    }

    private var loadingFolio: some View {
        VStack(alignment: .leading, spacing: PPSpace.md) {
            PPUniversalMediaRoundedShape(
                topRadius: PPUniversalCardMetrics.serviceMediaCornerRadius,
                bottomRadius: PPUniversalCardMetrics.serviceMediaCornerRadius
            )
                .fill(Color.ppSurfaceElevated)
                .homeDiscoverServiceMediaFrame(fullWidth: fullWidthServiceMedia,
                                               cardWidth: homeDiscoverServiceCardWidth,
                                               defaultHeight: compact ? 76 : 116)
            VStack(alignment: .leading, spacing: PPSpace.md) {
                Capsule().fill(Color.ppSurfaceElevated).frame(width: 80, height: 12)
                Capsule().fill(Color.ppSurfaceElevated).frame(height: 20)
                Capsule().fill(Color.ppSurfaceElevated).frame(height: 20).padding(.trailing, PPSpace.xxl)
                Capsule().fill(Color.ppSurfaceElevated).frame(width: 96, height: 20)
                Capsule().fill(Color.ppSurfaceElevated).frame(width: 80, height: 12)
                Divider()
                Capsule().fill(Color.ppSurfaceElevated).frame(width: 96, height: 20)
            }
            .padding(.horizontal, PPSpace.sm).padding(.bottom, PPSpace.md)
        }
        .padding(PPSpace.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.ppForeground, in: shape)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

/// A correctly proportioned, semantic placeholder for the existing image
/// pipeline. A raw SF Symbol in an aspect-fill UIImageView becomes a giant
/// cropped glyph. This small bounded cache keeps failure/loading artwork calm
/// without adding another loader, callback, observer or image-state owner.
@available(iOS 16.0, *)
private enum PPUniversalServiceArtworkPlaceholder {
    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 24
        cache.totalCostLimit = 4 * 1024 * 1024
        return cache
    }()

    static func image(symbol: String, size: CGSize, displayScale: CGFloat, isRightToLeft: Bool, dark: Bool, highContrast: Bool) -> UIImage {
        let width = size.width.isFinite && size.width > 0 ? ceil(min(size.width, 1200)) : 160
        let height = size.height.isFinite && size.height > 0 ? ceil(min(size.height, 300)) : 116
        let scale = displayScale.isFinite && displayScale > 0 ? min(displayScale, 4) : 1
        let key = "\(symbol)|\(width)|\(height)|\(scale)|\(isRightToLeft)|\(dark)|\(highContrast)" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        let traits = UITraitCollection(traitsFrom: [
            UITraitCollection(userInterfaceStyle: dark ? .dark : .light),
            UITraitCollection(accessibilityContrast: highContrast ? .high : .normal)
        ])
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { context in
            UIColor.ppSurfaceElevated.resolvedColor(with: traits).setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            if let glyph = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 28, weight: .regular))?
                .withTintColor(UIColor.ppTextSecondary.resolvedColor(with: traits), renderingMode: .alwaysOriginal) {
                // Keep the fallback clear of the trailing utility dock.
                let centerX = isRightToLeft ? width - min(36, width / 4) : min(36, width / 4)
                glyph.draw(at: CGPoint(x: centerX - glyph.size.width / 2, y: (height - glyph.size.height) / 2))
            }
        }
        cache.setObject(image, forKey: key, cost: Int(width * height * scale * scale * 4))
        return image
    }
}

@available(iOS 16.0, *)
private struct PPUniversalServiceEntrance: ViewModifier {
    let isReady: Bool
    let isMeasuring: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.ppUniversalHomeShelfEntrance) private var homeEntrance
    @State private var hasEntered = false
    @State private var isStopped = false

    @ViewBuilder
    func body(content: Content) -> some View {
        if isMeasuring {
            // UIKit sizing remains deterministic, with no entrance lifecycle.
            content
        } else {
            content
                .modifier(PPUniversalServiceEntrancePose(
                    progress: hasEntered ? 1 : 0,
                    isStatic: isStopped || !isReady || reduceMotion
                        || homeEntrance.isEnabled || UIAccessibility.isVoiceOverRunning
                ))
                .onAppear { enterIfNeeded() }
                .onChange(of: isReady) { ready in
                    if ready { enterIfNeeded() }
                    else if hasEntered { settleImmediately() }
                }
                .onChange(of: reduceMotion) { if $0 { settleImmediately() } }
                .onChange(of: homeEntrance.isEnabled) { if $0 { settleImmediately() } }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
                    settleImmediately()
                }
                .onReceive(NotificationCenter.default.publisher(for: UIAccessibility.voiceOverStatusDidChangeNotification)
                    .receive(on: RunLoop.main)) { _ in
                    if UIAccessibility.isVoiceOverRunning { settleImmediately() }
                }
                .onDisappear { settleImmediately() }
        }
    }

    private func enterIfNeeded() {
        guard isReady, !hasEntered else { return }
        guard !reduceMotion, !homeEntrance.isEnabled,
              !UIAccessibility.isVoiceOverRunning,
              UIApplication.shared.applicationState == .active else {
            settleImmediately()
            return
        }
        // Only this presentation value animates. Model updates and button
        // feedback retain their existing owners and never restart entrance.
        withAnimation(.easeOut(duration: 0.20)) { hasEntered = true }
    }

    private func settleImmediately() {
        var transaction = SwiftUI.Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            isStopped = true
            hasEntered = true
        }
    }
}

@available(iOS 16.0, *)
private struct PPUniversalServiceEntrancePose: AnimatableModifier {
    var progress: Double
    let isStatic: Bool

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        // The non-animated gate bypasses an in-flight interpolation on live
        // accessibility or lifecycle changes, even if its target is already 1.
        let amount = isStatic ? 1 : min(max(progress, 0), 1)
        content
            .opacity(0.90 + 0.10 * amount)
            .offset(y: CGFloat(8 * (1 - amount)))
    }
}

@available(iOS 16.0, *)
private struct PPUniversalServicePressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.82 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.988 : 1, anchor: .center)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: configuration.isPressed)
    }
}

// Reuse the four fixed locale and precision combinations on the rendering actor.
// Fractional amounts keep two digits. Currency order and isolation stay at the call sites.
@MainActor
private enum PPUniversalPriceNumber {
    private static let arabicWhole = make("ar_QA", minimum: 0)
    private static let arabicFraction = make("ar_QA", minimum: 2)
    private static let englishWhole = make("en_QA", minimum: 0)
    private static let englishFraction = make("en_QA", minimum: 2)

    private static func make(_ locale: String, minimum: Int) -> NumberFormatter {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: locale)
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 2
        formatter.minimumFractionDigits = minimum
        return formatter
    }

    static func format(_ value: Decimal, arabic: Bool) -> String {
        let number = NSDecimalNumber(decimal: value)
        let whole = number.doubleValue.truncatingRemainder(dividingBy: 1) == 0
        let formatter = arabic
            ? (whole ? arabicWhole : arabicFraction)
            : (whole ? englishWhole : englishFraction)
        return formatter.string(from: number) ?? number.stringValue
    }
}

// MARK: - Card Renderer

@available(iOS 16.0, *)
private struct PPUniversalDiscoveryLayout: Layout {
    let horizontal: Bool
    let mediaRatio: CGFloat
    let minimumMediaHeight: CGFloat
    var fixedMediaHeight: CGFloat? = nil

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } ?? 180
        guard subviews.count == 2 else { return CGSize(width: width, height: 0) }
        if horizontal {
            let mediaWidth = min(144, max(88, width * 0.32))
            let information = subviews[1].sizeThatFits(ProposedViewSize(width: max(1, width - mediaWidth), height: nil))
            return CGSize(width: width, height: max(minimumMediaHeight, max(mediaWidth * mediaRatio, information.height)))
        }
        let information = subviews[1].sizeThatFits(ProposedViewSize(width: width, height: nil))
        let mediaHeight = fixedMediaHeight ?? max(minimumMediaHeight, width * mediaRatio)
        return CGSize(width: width, height: mediaHeight + information.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        if horizontal {
            let mediaWidth = min(144, max(88, bounds.width * 0.32))
            let informationWidth = max(1, bounds.width - mediaWidth)
            subviews[0].place(
                at: bounds.origin,
                anchor: .topLeading,
                proposal: ProposedViewSize(width: mediaWidth, height: bounds.height)
            )
            subviews[1].place(
                at: CGPoint(x: bounds.minX + mediaWidth, y: bounds.minY),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: informationWidth, height: bounds.height)
            )
        } else {
            let mediaHeight = fixedMediaHeight ?? max(minimumMediaHeight, bounds.width * mediaRatio)
            subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(width: bounds.width, height: mediaHeight))
            subviews[1].place(
                at: CGPoint(x: bounds.minX, y: bounds.minY + mediaHeight),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: bounds.width, height: max(0, bounds.height - mediaHeight))
            )
        }
    }
}

@available(iOS 16.0, *)
private struct PPUniversalCardRenderer: View {
    @ObservedObject var store: PPUniversalCardStore
    private let usesIntrinsicDiscoveryHeight: Bool
    private let isMeasuring: Bool
    @State private var ownerName: String? = nil
    @State private var ownerAvatarURL: String? = nil
    @State private var ownerRating: Double = 0.0
    @State private var hasFetchedOwner = false
    @State private var isOpeningProviderProfile = false
    @AppStorage("PPShowProductProviders") private var showProductProviders = false
    @AppStorage("PPUserShowProductProviders") private var userShowProductProviders = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.isHomeFeedShelf) private var isHomeFeedShelf
    @Environment(\.ppUniversalHomeShelfEntrance) private var homeShelfEntrance
    @Environment(\.marketplaceThumbnailSize) private var marketplaceThumbnailSize
    @Environment(\.homeProductFacts) private var homeFacts

    private var boundHomeFacts: HomeProductFacts? {
        guard isHomeFeedShelf, let facts = homeFacts, facts.id == store.model.id else { return nil }
        return facts
    }

    private var productAvailability: PPUniversalAvailability? {
        guard let facts = boundHomeFacts else { return store.model.availability }
        var value = facts.family ?? store.model.availability
        value?.metaText = facts.measurement
        value?.metaSystemImage = facts.measurementSymbol
        return value
    }

    @Environment(\.homeProductInformationRegions) private var homeInformationRegions
    @State private var measuredHomeBodyHeight: CGFloat = 0
    @ScaledMetric(relativeTo: .headline) private var homeTitleMinimumHeight: CGFloat = 26
    @ScaledMetric(relativeTo: .caption) private var discoveryNoticeMinimumHeight: CGFloat = 32
    @ScaledMetric(relativeTo: .caption) private var providerCaptionFontSize: CGFloat = 10

    private var isCareMedicine: Bool {
        store.viewModel?.modelType == "VetMedicineModel"
    }

    private var cardRadius: CGFloat {
        PPUniversalCardMetrics.cornerRadius
    }
    private var mediaBottomRadius: CGFloat {
        // Provider/advertiser identity sits above the media canvas. When visible,
        // keep all four media corners optically balanced; otherwise pair the
        // concentric top curve with the shared mediaCornerRadius at the bottom.
        showsCardIdentityEntry
            ? mediaTopRadius
            : PPUniversalCardMetrics.mediaCornerRadius
    }

    private var isFoodPresentation: Bool {
        store.context == .food ||
            (store.context.isCatalogCommerce &&
                (store.viewModel?.modelContext == .forFood ||
                    (store.viewModel?.modelObject as? PetAccessory)?.isFood == true))
    }

    private var isProductCommercePresentation: Bool {
        isFoodPresentation ||
            store.context.isCatalogCommerce ||
            store.context == .market ||
            store.context == .accessory ||
            store.context == .savedForLater ||
            store.viewModel?.modelContext == .forMarket ||
            store.viewModel?.modelContext == .forContextAccessory ||
            (store.viewModel?.modelObject is PetAccessory) ||
            store.model.usesQuantityControl ||
            store.model.prefersContainedImage ||
            (store.viewModel != nil && (
                PPUniversalCellSwiftUIBridge.isAccessoryViewModel(store.viewModel!) ||
                PPUniversalCellSwiftUIBridge.usesQuantityControl(for: store.viewModel!)
            ))
    }

    private var isProductImagePresentation: Bool {
        isFoodPresentation || isProductCommercePresentation
    }

    private var productProviderAccessory: PetAccessory? {
        guard (isProductCommercePresentation || isCareMedicine),
              !isAdsMode,
              !store.model.isSkeleton,
              let accessory = store.viewModel?.modelObject as? PetAccessory,
              PPAccessoryViewerLegacyBridge.isProviderMarketplace(accessory)
        else {
            return nil
        }
        let ownerID = accessory.ownerID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !ownerID.isEmpty, ownerID.lowercased() != "unknown" else {
            return nil
        }
        return accessory
    }

    private var isShowProductProvidersEnabled: Bool {
        showProductProviders && userShowProductProviders
    }

    private var showsAddToCart: Bool {
        store.context != .savedForLater && store.model.usesQuantityControl &&
            !store.isOutOfStock && !store.requiresVariantSelection && store.quantity == 0 &&
            showsBottomCTA && !store.isContextFocused
    }

    private var showsPriceToCTASeparator: Bool {
        !showsAddToCart && !isShowProductProvidersEnabled
    }

    private var showsProductProviderEntry: Bool {
        showProductProviders && userShowProductProviders && productProviderAccessory != nil
    }

    private var petAdAdvertiser: PetAd? {
        guard store.context.isAdvertisement, !store.model.isSkeleton,
              let ad = store.viewModel?.modelObject as? PetAd else { return nil }
        let uid = ad.ownerID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !uid.isEmpty, uid.lowercased() != "unknown" else { return nil }
        return ad
    }

    private var showsPetAdAdvertiserEntry: Bool {
        showProductProviders && userShowProductProviders && petAdAdvertiser != nil
    }

    private var showsCardIdentityEntry: Bool {
        showsProductProviderEntry || showsPetAdAdvertiserEntry
    }

    private var petAdAdvertiserDisplayName: String {
        let resolved = ownerName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return resolved.isEmpty
            ? PPPetAdLocalization.text("pet_ad_viewer_seller_role", fallback: Language.isRTL() ? "المعلن" : "Advertiser")
            : resolved
    }

    private var productProviderDisplayName: String {
        let resolved = ownerName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return resolved.isEmpty
            ? PPProviderStorefrontL10n.text("provider_marketplace_title")
            : resolved
    }

    private var usesProductCardActionStyle: Bool {
        store.model.usesQuantityControl || store.context == .savedForLater
    }

    init(store: PPUniversalCardStore, usesIntrinsicDiscoveryHeight: Bool = false, isMeasuring: Bool = false) {
        self.store = store
        self.usesIntrinsicDiscoveryHeight = usesIntrinsicDiscoveryHeight
        self.isMeasuring = isMeasuring
    }

    private var mediaOuterInset: CGFloat {
        if store.layout.isHorizontal && !dynamicTypeSize.isAccessibilitySize {
            return isFoodPresentation || isProductCommercePresentation || isAdsMode ? 4 : 9
        }
        return store.model.prefersEdgeToEdgeMedia ? 0 : (store.isHomePresentation ? 3 : 4)
    }

    private var mediaTopRadius: CGFloat {
        // The media starts inside the card by mediaOuterInset. Subtracting
        // that inset from the card radius preserves the same outer top curve
        // instead of giving the image a visibly tighter, independent radius.
        let radius = max(0, cardRadius - mediaOuterInset)
        return showsCardIdentityEntry
            ? min(radius, PPUniversalCardMetrics.identityMediaCornerRadius)
            : radius
    }

    private var imageTopRadius: CGFloat {
        max(0, mediaTopRadius - mediaContentInset)
    }

    private var imageBottomRadius: CGFloat {
        showsCardIdentityEntry
            ? imageTopRadius
            : max(0, mediaBottomRadius - mediaContentInset)
    }

    var body: some View {
        Group {
            if store.context == .services {
                PPUniversalServiceCard(
                    store: store,
                    ownerName: ownerName,
                    ownerAvatarURL: ownerAvatarURL,
                    ownerRating: ownerRating,
                    isMeasuring: isMeasuring
                )
                .id(store.model.id)
            } else if store.model.isSkeleton {
                PPUniversalSkeletonCard(
                    horizontal: store.layout.isHorizontal,
                    catalog: store.context.isCatalogCommerce,
                    cardRadius: cardRadius,
                    mediaTopRadius: mediaTopRadius,
                    mediaBottomRadius: mediaBottomRadius
                )
            } else if usesCompanionCard {
                companionCard
            } else {
                VStack(spacing: 8) {
                    if store.showsOwnerRow && !showsCardIdentityEntry {
                        ownerDetailsRow
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 18)
                                    .fill(Color.ppForeground)
                                    .shadow(color: .black.opacity(0.06), radius: 8, x: 0, y: 4)
                            )
                            .transition(
                                reduceMotion
                                    ? .identity
                                    : .asymmetric(
                                        insertion: .scale(scale: 0.92, anchor: .top)
                                            .combined(with: .opacity)
                                            .combined(with: .offset(y: -6)),
                                        removal: .scale(scale: 0.94, anchor: .top)
                                            .combined(with: .opacity)
                                            .combined(with: .offset(y: -4))
                                    )
                            )
                    }

                    if usesIntrinsicDiscoveryHeight && store.layout != .focus && (isFoodPresentation || isAdsMode || isProductCommercePresentation || store.layout == .pinterest) {
                        intrinsicDiscoveryCard
                    } else {
                        GeometryReader { proxy in
                            cardLayout(size: proxy.size)
                        }
                    }
                }
                .animation(
                    reduceMotion
                        ? nil
                        : .spring(
                            response: 0.38,
                            dampingFraction: 0.82,
                            blendDuration: 0.08
                        ),
                    value: store.showsOwnerRow
                )
                .animation(
                    reduceMotion
                        ? nil
                        : .spring(response: 0.34, dampingFraction: 0.86, blendDuration: 0.06),
                    value: showsCardIdentityEntry
                )
                .animation(
                    reduceMotion
                        ? nil
                        : .spring(
                            response: 0.38,
                            dampingFraction: 0.82,
                            blendDuration: 0.08
                        ),
                    value: store.isContextFocused
                )
            }
        }
        .padding(.horizontal, 3)
        .padding(.vertical, 2)
        .environment(
            \.layoutDirection,
            store.isRightToLeft ? .rightToLeft : .leftToRight
        )
        .onDisappear {
            if !isMeasuring { store.cartVisibilityChanged(false) }
            store.collapseStepperAfterDisappearance()
        }
        .sheet(item: $store.variantSelection, onDismiss: {
            store.refreshCartQuantity()
            NotificationCenter.default.post(name: NSNotification.Name("kCartUpdatedNotification"), object: nil)
            NotificationCenter.default.post(name: NSNotification.Name("CartUpdated"), object: nil)
            NotificationCenter.default.post(name: NSNotification.Name("PPCartDidChangeNotification"), object: nil)
            DispatchQueue.main.async {
                if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                   let window = scene.windows.first(where: { $0.isKeyWindow }),
                   let rootVC = window.rootViewController as? PPRootTabBarController {
                    let target = (rootVC.selectedViewController as? UINavigationController)?.topViewController
                        ?? (rootVC.selectedViewController as? UINavigationController)?.visibleViewController
                        ?? rootVC.selectedViewController
                    if let target {
                        PPRootLegacyAdapter.applySurface(for: target, animated: true)
                    }
                }
            }
        }) { selection in
            if #available(iOS 16.4, *) {
                PPUniversalVariantPicker(accessory: selection.accessory)
                    .presentationCornerRadius(42)
                    .presentationBackground(.clear)
            } else {
                PPUniversalVariantPicker(accessory: selection.accessory)
            }
        }
        .onAppear {
            if !isMeasuring {
                store.cartVisibilityChanged(true)
                store.refreshFavorite(feed: isHomeFeedShelf || marketplaceThumbnailSize != nil)
            }
            if !isMeasuring && (store.showsOwnerRow || showsCardIdentityEntry) {
                fetchOwnerIfNeeded()
            }
        }
        .onChange(of: store.favoriteIdentity) { _ in
            if !isMeasuring { store.refreshFavorite(feed: isHomeFeedShelf || marketplaceThumbnailSize != nil) }
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("PPUniversalFavoriteChanged"))) { note in
            if !isMeasuring { store.receiveFavoriteChange(note) }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            if !isMeasuring { store.refreshFavorite(force: true, feed: isHomeFeedShelf || marketplaceThumbnailSize != nil) }
        }
        .onChange(of: showProductProviders) { enabled in
            guard !isMeasuring, enabled, showsCardIdentityEntry else { return }
            fetchOwnerIfNeeded()
        }
        .onChange(of: userShowProductProviders) { enabled in
            guard !isMeasuring, enabled, showsCardIdentityEntry else { return }
            fetchOwnerIfNeeded()
        }
        .onChange(of: store.showsOwnerRow) { showsOwnerRow in
            guard !isMeasuring && showsOwnerRow else { return }
            fetchOwnerIfNeeded()
        }
        .onChange(of: ownerProfileIdentity) { _ in
            ownerName = nil
            ownerAvatarURL = nil
            ownerRating = 0
            hasFetchedOwner = false
            isOpeningProviderProfile = false
            if !isMeasuring && (store.showsOwnerRow || showsCardIdentityEntry) {
                fetchOwnerIfNeeded()
            }
        }
    }

    @ViewBuilder
    private func cardLayout(size: CGSize) -> some View {
        if isFoodPresentation || isAdsMode || isProductCommercePresentation || store.layout == .pinterest {
            discoveryCardLayout(size: size)
        } else {
            legacyCardLayout(size: size)
        }
    }

    private var hasMediaNotices: Bool {
        store.model.badgeText?.isEmpty == false ||
            store.model.reasonText?.isEmpty == false ||
            (store.discountStyle == .badge && store.model.discountText?.isEmpty == false)
    }

    private var showsMediaMeasurement: Bool {
        isProductCommercePresentation && !isAdsMode && !store.context.isServiceLike &&
            PPUniversalMediaMeasurement.canOverlay(
                text: productAvailability?.metaText,
                symbol: productAvailability?.metaSystemImage,
                dynamicTypeSize: dynamicTypeSize,
                compact: store.layout.isHorizontal,
                hasCompetingNotices: hasMediaNotices,
                hasVideo: store.model.videoURL != nil
            )
    }

    private var discoveryMinimumMediaHeight: CGFloat {
        // Leave the top controls and the bottom measurement in distinct lanes.
        (showsMediaMeasurement ? 94 : 64) + (hasMediaNotices ? discoveryNoticeMinimumHeight : 0)
    }

    private var discoveryMediaRatio: CGFloat {
        if isFoodPresentation {
            return 0.90
        }
        if isProductCommercePresentation {
            return 0.90
        }
        return min(max(store.model.preferredAspectRatio, 0.84), 1.20)
    }

    @ViewBuilder
    private var discoveryMedia: some View {
        if isMeasuring {
            Color.clear
        } else {
            cardTapMedia
        }
    }

    /// Provider-enabled product cards give the media canvas and its image the
    /// same logical leading/trailing inset. The disabled branch deliberately
    /// returns the original media view unchanged to preserve existing geometry.
    @ViewBuilder
    private var providerInsetDiscoveryMedia: some View {
        if showsCardIdentityEntry {
            discoveryMedia
                .padding(.horizontal, PPUniversalCardMetrics.productProviderMediaHorizontalInset)
        } else {
            discoveryMedia
        }
    }

    private var intrinsicDiscoveryCard: some View {
        let discoveryContent = PPUniversalDiscoveryLayout(
            horizontal: store.layout.isHorizontal && !dynamicTypeSize.isAccessibilitySize,
            mediaRatio: discoveryMediaRatio,
            minimumMediaHeight: discoveryMinimumMediaHeight,
            fixedMediaHeight: (isHomeFeedShelf || store.isNovaPresentation) ? homeMediaHeight + homeMediaCredit : nil
        ) {
            providerInsetDiscoveryMedia
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            discoveryInformation.fixedSize(horizontal: false, vertical: true)
        }
        .padding(store.model.prefersEdgeToEdgeMedia ? 0 : (isHomeFeedShelf ? mediaOuterInset : 4))

        // Provider identity belongs to the product card itself. Keeping it in
        // this surface makes the profile entry travel with its product during
        // shelf measurement, reuse and horizontal scrolling.
        let card = VStack(spacing: 0) {
            if showsCardIdentityEntry {
                cardIdentityEntryRow
                    .transition(reduceMotion ? .identity : .opacity)
            }
            discoveryContent
        }
        return decoratedCard(card)
    }

    // Fixed Home, focus and UIKit hosts allocate the photograph first. Only
    // those explicitly bounded hosts may scroll overflowing information.
    private func discoveryCardLayout(size: CGSize) -> some View {
        let horizontal = store.layout.isHorizontal && !dynamicTypeSize.isAccessibilitySize
        let inset: CGFloat = store.model.prefersEdgeToEdgeMedia ? 0 : (store.isHomePresentation ? 3 : 4)
        let contentWidth = max(1, size.width - inset * 2)
        let providerHeaderHeight: CGFloat = showsCardIdentityEntry
            ? (dynamicTypeSize.isAccessibilitySize ? 64 : 48)
            : 0
        let contentHeight = max(0, size.height - providerHeaderHeight)
        let desiredMediaHeight = store.isHomePresentation && store.layout != .focus
            ? homeMediaHeight
            : contentWidth * discoveryMediaRatio
        let mediaHeight = store.layout == .focus
            ? max(discoveryMinimumMediaHeight, min(desiredMediaHeight, contentHeight * 0.50))
            : max(discoveryMinimumMediaHeight, desiredMediaHeight)
        let discoveryContent = Group {
            if horizontal {
                HStack(alignment: .top, spacing: 0) {
                    providerInsetDiscoveryMedia
                        .frame(width: min(144, max(88, size.width * 0.32)))
                        .frame(maxHeight: .infinity)
                    discoveryInformationViewport
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                .padding(4)
            } else {
                VStack(spacing: 0) {
                    providerInsetDiscoveryMedia
                        .frame(maxWidth: .infinity)
                        .frame(height: mediaHeight)
                        .modifier(PPUniversalHomeShelfMediaSettle(state: homeShelfEntrance))
                    Group {
                        if store.isHomePresentation && !isAdsMode &&
                            (isFoodPresentation || isProductCommercePresentation) {
                            homePinnedFoodInformation
                        } else {
                            discoveryInformationViewport
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: max(0, contentHeight - mediaHeight - inset - (store.isHomePresentation ? 2 : 4)), alignment: .topLeading)
                    .modifier(PPUniversalHomeShelfInformationDock(state: homeShelfEntrance))
                }
                .padding(.horizontal, inset)
                .padding(.top, inset)
                .padding(.bottom, store.isHomePresentation ? 2 : 4)
            }
        }
        let card = VStack(spacing: 0) {
            if showsCardIdentityEntry {
                cardIdentityEntryRow
                    .transition(reduceMotion ? .identity : .opacity)
            }
            discoveryContent
                .frame(height: contentHeight, alignment: .top)
        }
        return decoratedCard(card, size: size)
    }

    /// Only the Home product shelf pins the purchase action. Descriptions,
    /// prices and availability can vary without shifting the CTA between
    /// neighboring cards; scrolling is limited to overflowing information.
    private var homePinnedFoodInformation: some View {
        VStack(spacing: 0) {
            ViewThatFits(in: .vertical) {
                foodInformation(showsAction: false)
                    .fixedSize(horizontal: false, vertical: true)
                ScrollView(.vertical, showsIndicators: false) {
                    foodInformation(showsAction: false)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: showsAddToCart ? .bottom : .top)

            if showsBottomCTA && !store.isContextFocused {
                VStack(spacing: 0) {
                    if showsPriceToCTASeparator {
                        PPUniversalFadedHairline(tint: Color.ppSeparator)
                            .padding(.bottom, 7)
                    }
                    foodPrimaryAction
                        .frame(height: homeCartActionHeight)
                }
                .padding(.horizontal, store.isHomePresentation ? 8 : 12)
                .padding(.bottom, store.isHomePresentation ? 8 : 12)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var discoveryInformationViewport: some View {
        Group {
            if store.context == .savedForLater {
                VStack(spacing: 0) {
                    ViewThatFits(in: .vertical) {
                        foodInformation(showsAction: false).fixedSize(horizontal: false, vertical: true)
                        ScrollView(.vertical, showsIndicators: false) {
                            foodInformation(showsAction: false).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                    // Reuse the universal commerce CTA so hit testing, accessibility,
                    // visual treatment and action routing share one implementation.
                    VStack(spacing: 0) {
                        if showsPriceToCTASeparator {
                            PPUniversalFadedHairline(tint: Color.ppSeparator)
                                .padding(.bottom, 7)
                        }
                        foodPrimaryAction
                            .frame(height: homeCartActionHeight)
                    }
                    .padding(.horizontal, 9)
                    .padding(.bottom, 9)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                standardDiscoveryInformationViewport
            }
        }
    }

    private var standardDiscoveryInformationViewport: some View {
        ViewThatFits(in: .vertical) {
            discoveryInformation
                .fixedSize(horizontal: false, vertical: true)
            ScrollView(.vertical) {
                discoveryInformation
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private var discoveryInformation: some View {
        if isCareMedicine {
            careMedicineInformation
        } else if (isFoodPresentation || isProductCommercePresentation) && !isAdsMode {
            foodInformation
        } else {
            petAdvertisementInformation
        }
    }

    // Pure Commerce: photograph first, one continuous information surface.
    // Only the complete facts block participates in Home shelf alignment.
    private var allowsAdaptiveHomeMedia: Bool {
        isHomeFeedShelf && !isMeasuring && !isAdsMode && !store.context.isServiceLike
            && !store.layout.isHorizontal && !dynamicTypeSize.isAccessibilitySize
            && (isProductCommercePresentation || isCareMedicine)
    }

    private var homeMediaCredit: CGFloat {
        guard allowsAdaptiveHomeMedia else { return 0 }
        return HomeProductMediaCredit.resolve(
            body: homeInformationRegions[.commerceBody],
            ownBody: measuredHomeBodyHeight,
            mediaHeight: homeMediaHeight
        )
    }

    private var commerceIdentity: some View {
        VStack(alignment: .leading, spacing: 2) {
            discoveryTitle
            if store.isNovaPresentation {
                if let description = novaDescriptionText {
                    novaCardDescriptionText(description)
                }
            } else if let subtitle = discoveryText(store.model.subtitle) {
                discoverySecondaryText(subtitle)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // Only the Pet Care catalogue supplies this field. Other medicine cards,
    // including marketplace and Home, keep their existing action layouts.
    private var usesCompanionCard: Bool {
        isCareMedicine && store.usesCarePalette && !store.isHomePresentation &&
            store.viewModel?.careListedSpeciesText != nil
    }

    private var companionInk: Color {
        if colorSchemeContrast == .increased { return .ppTextPrimary }
        return colorScheme == .dark ? Color(red: 0.61, green: 0.87, blue: 0.83) : .ppCarePrimaryAction
    }

    private var companionPlate: Color {
        if colorScheme == .dark { return .ppSecondarySurface }
        let even = (store.viewModel?.indexPath?.item ?? 0).isMultiple(of: 2)
        return even ? Color(red: 0.99, green: 0.96, blue: 0.92) : Color(red: 0.96, green: 0.96, blue: 0.97)
    }

    private var companionMedia: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return companionPlate
            .aspectRatio(1.06, contentMode: .fit)
            .frame(maxHeight: 300)
            .overlay {
                if !isMeasuring {
                    mediaContent
                        .padding(12)
                        .blendMode(colorScheme == .light ? .multiply : .normal)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .compositingGroup()
            .clipShape(shape)
            .overlay {
                if store.isSelected || colorSchemeContrast == .increased {
                    shape.strokeBorder(companionInk, lineWidth: store.isSelected ? 2 : 1)
                        .allowsHitTesting(false)
                }
            }
    }

    private var companionTitle: some View {
        let title = Text(verbatim: store.model.title)
            .font(.custom("Beiruti-Bold", size: 18, relativeTo: .headline))
            .foregroundStyle(store.palette.ink)
        return Group {
            if dynamicTypeSize.isAccessibilitySize {
                title.lineLimit(nil)
            } else {
                title.lineLimit(2, reservesSpace: true)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var companionCard: some View {
        let available = store.viewModel?.careListingAvailable == true
        let accessibility = dynamicTypeSize.isAccessibilitySize
        return Button(action: store.tapCard) {
            VStack(alignment: .leading, spacing: 5) {
                companionMedia
                    .padding(.bottom, 3)
                companionTitle
                Text(verbatim: store.viewModel?.careListedSpeciesText ?? "")
                    .font(.custom("Beiruti-Medium", size: 14, relativeTo: .subheadline))
                    .foregroundStyle(discoverySecondaryInk)
                    .lineLimit(accessibility ? nil : 2)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Image(systemName: available ? "checkmark.circle" : "minus.circle")
                        .font(.footnote.weight(.medium))
                        .accessibilityHidden(true)
                    Text(verbatim: store.viewModel?.availabilityText ?? "")
                        .font(.custom("Beiruti-Bold", size: 15, relativeTo: .footnote))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(available ? companionInk : store.palette.ink)
                Spacer(minLength: 0)
                HStack(spacing: 4) {
                    discoveryPrimaryPriceCluster
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.forward")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(companionInk)
                        .frame(width: 34, height: 34)
                        .background(companionInk.opacity(0.11), in: Circle())
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 38)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, maxHeight: isMeasuring ? nil : .infinity, alignment: .topLeading)
            .contentShape(Rectangle())
        }
        .buttonStyle(PPUniversalScaleButtonStyle())
        .accessibilityHint(PPUniversalCardStore.localized("pet_care_details_button", fallback: ""))
        .accessibilityAddTraits(store.isSelected ? [.isSelected] : [])
        .overlay(alignment: .topLeading) {
            if store.canShowFavorite {
                favoriteControl.padding(6)
            }
        }
    }

    private var careMedicineInformation: some View {
        foodInformation
    }

    private var foodInformation: some View {
        foodInformation(showsAction: true)
    }

    private func foodInformation(showsAction: Bool) -> some View {
        // The saved grid owns its action row. Keep pack, price and stock
        // together without tightening the spacing at accessibility sizes.
        let compact = store.context == .savedForLater && !dynamicTypeSize.isAccessibilitySize
        return VStack(alignment: .leading, spacing: showsAddToCart ? 5 : (compact ? 6 : 8)) {
            scopedCardNavigationTarget(
                VStack(alignment: .leading, spacing: compact ? 4 : 6) {
                    commerceIdentity
                    foodPurchaseInformation
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            )
            .homeProductInformationRegion(.commerceBody, enabled: isHomeFeedShelf && !isMeasuring,
                                          mediaCredit: homeMediaCredit, alignment: .bottomLeading,
                                          onMeasure: { if measuredHomeBodyHeight != $0 { measuredHomeBodyHeight = $0 } })

            if showsAction && showsBottomCTA && !store.isContextFocused {
                foodPrimaryAction
                    .frame(maxWidth: .infinity)
                    .padding(.top, showsPriceToCTASeparator ? 7 : 0)
                    .overlay(alignment: .top) {
                        if showsPriceToCTASeparator {
                            PPUniversalFadedHairline(tint: Color.ppSeparator)
                        }
                    }
            }
        }
        .padding(.horizontal, store.isHomePresentation ? 7 : 9)
        .padding(.top, 8)
        .padding(.bottom, !showsAction && showsAddToCart ? 5 : (store.isHomePresentation ? 7 : 9))
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var foodPrimaryAction: some View {
        Group {
            if isMeasuring {
                if usesProductCardActionStyle {
                    commerceActionLabel
                } else {
                    standardPrimaryActionLabel
                }
            } else {
                primaryAction
            }
        }
        .frame(minHeight: (isHomeFeedShelf || store.isNovaPresentation) ? homeCartActionHeight : (store.isHomePresentation ? 36 : 44))
    }

    /// The product information follows direction F (Cohesive Value Bar): identity
    /// first, optional secondary specs (variants / non-overlaid measurement) second,
    /// and a single-row closing value bar pairing Price (leading) with the Stock
    /// Availability Badge (trailing), cleanly separated by a 0.5pt hairline.
    /// This region contains labels only; the action slot below remains separate.
    private var hasCommerceFacts: Bool {
        boundHomeFacts?.compatibility != nil ||
            discoveryText(store.model.variantInfoText) != nil ||
            (!showsMediaMeasurement && discoveryText(productAvailability?.metaText) != nil)
    }

    private var commerceAvailabilityText: String? {
        discoveryText(productAvailability?.text)
    }

    @ViewBuilder
    private var commerceFactItems: some View {
        if let note = boundHomeFacts?.compatibility {
            discoveryFact(
                note,
                symbol: "pawprint",
                color: store.palette.secondaryInk,
                maximumLines: 2
            )
        }
        if let variant = discoveryText(store.model.variantInfoText) {
            discoveryFact(
                variant,
                symbol: discoveryText(store.model.variantInfoIconName) ?? "square.2.layers.3d",
                color: store.palette.secondaryInk,
                maximumLines: 2
            )
        }
        commerceMetadataLine
    }

    @ViewBuilder
    private var commerceFactsRegion: some View {
        if hasCommerceFacts {
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 4) {
                        commerceFactItems
                    }
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            commerceFactItems
                        }
                        .fixedSize(horizontal: true, vertical: false)

                        VStack(alignment: .leading, spacing: 4) {
                            commerceFactItems
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 7)
            .overlay(alignment: .top) {
                PPUniversalFadedHairline(tint: Color.ppSeparator)
            }
        }
    }

    @ViewBuilder
    private var foodPurchaseInformation: some View {
        VStack(alignment: .leading, spacing: 7) {
            commerceFactsRegion
            if hasPrice || commerceAvailabilityText != nil {
                commercePriceAndAvailabilityRow
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Unified single-row value bar: dominant price at logical leading and the
    /// high-contrast stock availability badge at logical trailing, with elastic
    /// ViewThatFits stacking when narrow widths or accessibility type require it.
    private var commercePriceAndAvailabilityRow: some View {
        VStack(alignment: .leading, spacing: store.isHomePresentation ? 2 : 3) {
            if hasPrice, commerceAvailabilityText != nil {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 5) {
                        discoveryPrice
                        commerceAvailabilityLine
                    }
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .center, spacing: 6) {
                            discoveryPrimaryPriceCluster
                                .fixedSize(horizontal: true, vertical: false)
                            Spacer(minLength: 4)
                            commerceAvailabilityBadge(singleLine: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        VStack(alignment: .leading, spacing: 4) {
                            discoveryPrimaryPriceCluster
                            commerceAvailabilityLine
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    discoverySupportingPriceDetails
                }
            } else if hasPrice {
                discoveryPrice
            } else {
                commerceAvailabilityLine
            }
        }
        .padding(.top, 7)
        .overlay(alignment: .top) {
            PPUniversalFadedHairline(tint: Color.ppSeparator)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: productAvailability?.text ?? "")
    }

    /// Availability is a factual state rendered as a high-contrast semantic badge
    /// paired with price in the unified value bar (or stacked cleanly on reflow).
    @ViewBuilder
    private var commerceAvailabilityLine: some View {
        commerceAvailabilityBadge(singleLine: false)
    }

    @ViewBuilder
    private func commerceAvailabilityBadge(singleLine: Bool) -> some View {
        if let availability = productAvailability,
           let text = discoveryText(availability.text) {
            PPUniversalStockAvailabilityBadge(
                text: text,
                tone: availability.tone,
                compact: store.isHomePresentation || store.layout.isHorizontal,
                singleLine: singleLine,
                semanticAccent: semanticAccent,
                symbolOverride: commerceAvailabilitySymbol(availability.tone)
            )
        }
    }

    private func commerceAvailabilitySymbol(_ tone: PPUniversalAvailability.Tone) -> String {
        PPUniversalStockAvailabilityBadge.symbol(for: tone)
    }

    /// Long or accessibility-size package metadata stays in the body; the
    /// compact measurement badge otherwise owns this fact on the media.
    @ViewBuilder
    private var commerceMetadataLine: some View {
        if !showsMediaMeasurement, let metadata = discoveryText(productAvailability?.metaText) {
            discoveryFact(
                metadata,
                symbol: discoveryText(productAvailability?.metaSystemImage) ?? "info.circle",
                color: store.palette.secondaryInk,
                maximumLines: 2
            )
        }
    }

    @ViewBuilder
    private var petAdvertisementInformation: some View {
        if isAdsMode {
            scopedCardNavigationTarget(adsPetAdvertisementInformation)
        } else {
            // Keep adoption and other non-Ads pet cards on their existing layout.
            scopedCardNavigationTarget(
                VStack(alignment: .leading, spacing: store.isHomePresentation ? 4 : 8) {
                    discoveryTitle
                    if let identity = discoveryText(store.model.availability?.text) {
                        discoverySecondaryText(identity)
                    }
                    if store.isNovaPresentation, let description = novaDescriptionText {
                        novaCardDescriptionText(description)
                    }
                    if let location = discoveryText(store.model.subtitle),
                       !(store.isNovaPresentation && location == novaDescriptionText) {
                        let unspecified = location == PPUniversalCardStore.localized("ad_no_location_placeholder", fallback: "Location not specified")
                        discoveryFact(location, symbol: unspecified ? "mappin.slash" : "mappin.and.ellipse", color: store.palette.secondaryInk)
                            .accessibilityLabel("\(PPUniversalCardStore.localized("location", fallback: "Location")): \(location)")
                    }
                    if store.model.gender != nil || petAdvertisementIsSold {
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .firstTextBaseline, spacing: store.isHomePresentation ? 6 : 12) {
                                petAdvertisementFacts
                            }
                            .fixedSize(horizontal: true, vertical: false)
                            VStack(alignment: .leading, spacing: store.isHomePresentation ? 2 : 4) {
                                petAdvertisementFacts
                            }
                        }
                    }
                    if let metadata = discoveryText(store.model.availability?.metaText) {
                        discoveryFact(metadata, symbol: store.model.availability?.metaSystemImage ?? "info.circle", color: store.palette.secondaryInk)
                    }
                    if hasPrice {
                        discoveryPrice
                            .padding(.top, 2)
                    }
                }
                .padding(store.isHomePresentation ? 8 : 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            )
        }
    }

    /// Ads mode follows the approved pet-ad ledger: name and identity first,
    /// location/gender/status facts together, and the asking price last.
    /// No buttons, media views or cart controls are owned by this information view.
    private var adsPetAdvertisementInformation: some View {
        VStack(alignment: .leading, spacing: store.isHomePresentation ? 5 : 7) {
            discoveryTitle
            if let identity = discoveryText(store.model.availability?.text) {
                discoverySecondaryText(identity)
            }
            if store.isNovaPresentation, let description = novaDescriptionText {
                novaCardDescriptionText(description)
            }
            adsPetAdvertisementFactsRegion
            if hasPrice {
                // Market value-bar rhythm: the closing price owns its own
                // edge-faded top hairline instead of a hard rule under the facts.
                discoveryPrice
                    .padding(.top, 7)
                    .overlay(alignment: .top) {
                        PPUniversalFadedHairline(tint: Color.ppSeparator)
                    }
            }
        }
        .padding(store.isHomePresentation ? 8 : 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var hasAdsPetAdvertisementFacts: Bool {
        discoveryText(store.model.subtitle) != nil ||
            store.model.gender != nil || petAdvertisementIsSold ||
            discoveryText(store.model.availability?.metaText) != nil
    }

    @ViewBuilder
    private var adsPetAdvertisementFactItems: some View {
        if let location = discoveryText(store.model.subtitle) {
            let unspecified = location == PPUniversalCardStore.localized("ad_no_location_placeholder", fallback: "Location not specified")
            discoveryFact(
                location,
                symbol: unspecified ? "mappin.slash" : "mappin.and.ellipse",
                color: store.palette.secondaryInk,
                maximumLines: 2
            )
            .accessibilityLabel("\(PPUniversalCardStore.localized("location", fallback: "Location")): \(location)")
        }
        if let gender = store.model.gender {
            discoveryFact(genderTitle(gender), symbol: "pawprint", color: store.palette.secondaryInk)
                .accessibilityLabel("\(PPUniversalCardStore.localized("Gender", fallback: "Gender")): \(genderTitle(gender))")
        }
        if petAdvertisementIsSold {
            discoveryFact(
                PPUniversalCardStore.localized("Sold", fallback: "Sold"),
                symbol: "checkmark.circle",
                color: store.palette.secondaryInk
            )
        }
        if let metadata = discoveryText(store.model.availability?.metaText) {
            discoveryFact(
                metadata,
                symbol: discoveryText(store.model.availability?.metaSystemImage) ?? "info.circle",
                color: store.palette.secondaryInk,
                maximumLines: 2
            )
        }
    }

    @ViewBuilder
    private var adsPetAdvertisementFactsRegion: some View {
        if hasAdsPetAdvertisementFacts {
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 4) {
                        adsPetAdvertisementFactItems
                    }
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            adsPetAdvertisementFactItems
                        }
                        .fixedSize(horizontal: true, vertical: false)

                        VStack(alignment: .leading, spacing: 4) {
                            adsPetAdvertisementFactItems
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 7)
            .overlay(alignment: .top) {
                PPUniversalFadedHairline(tint: Color.ppSeparator)
            }
        }
    }

    @ViewBuilder
    private var petAdvertisementFacts: some View {
        if let gender = store.model.gender {
            discoveryFact(genderTitle(gender), symbol: "pawprint", color: store.palette.secondaryInk)
                .accessibilityLabel("\(PPUniversalCardStore.localized("Gender", fallback: "Gender")): \(genderTitle(gender))")
        }
        if petAdvertisementIsSold {
            discoveryFact(PPUniversalCardStore.localized("Sold", fallback: "Sold"), symbol: "checkmark.circle", color: store.palette.secondaryInk)
        }
    }

    private var petAdvertisementIsSold: Bool {
        if let advertisement = store.viewModel?.modelObject as? PetAd {
            return advertisement.isSold
        }
        return store.model.availability?.tone == .unavailable
    }

    private var discoveryTitle: some View {
        Text(store.model.title)
            .font(
                .custom(
                    "Beiruti-Bold",
                    size: store.isHomePresentation
                        ? (isAdsMode ? 14.5 : 16.0)
                        : (isAdsMode ? 20 : 17),
                    relativeTo: .headline
                )
            )
            .foregroundStyle(store.palette.ink)
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
            .minimumScaleFactor(isHomeFeedShelf ? 1.0 : (store.isHomePresentation ? 0.85 : 1.0))
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel(store.model.title)
            .accessibilityAddTraits(.isHeader)
    }

    private var novaDescriptionText: String? {
        guard store.isNovaPresentation,
              let raw = store.novaDescriptionText?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else {
            return nil
        }
        let cleanTitle = store.model.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.caseInsensitiveCompare(cleanTitle) == .orderedSame {
            return nil
        }
        if let identity = discoveryText(store.model.availability?.text),
           raw.caseInsensitiveCompare(identity) == .orderedSame {
            return nil
        }
        return raw
    }

    private func novaCardDescriptionText(_ text: String) -> some View {
        Text(text)
            .font(.custom("Beiruti-Medium", size: 12, relativeTo: .subheadline))
            .foregroundStyle(discoverySecondaryInk)
            .lineLimit(2)
            .truncationMode(.tail)
            .fixedSize(horizontal: false, vertical: true)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func discoverySecondaryText(_ text: String) -> some View {
        Text(text)
            .font(.custom("Beiruti-Medium", size: store.isHomePresentation ? 12 : 14, relativeTo: .subheadline))
            .foregroundStyle(discoverySecondaryInk)
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
            .fixedSize(horizontal: false, vertical: true)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func discoveryFact(
        _ text: String,
        symbol: String,
        color: Color,
        maximumLines: Int = 1
    ) -> some View {
        PPUniversalDiscoveryFact(
            text: text, symbol: symbol, iconColor: color,
            compact: store.isHomePresentation, maximumLines: maximumLines
        )
        .foregroundStyle(discoverySecondaryInk)
    }

    private var discoverySecondaryInk: Color {
        colorSchemeContrast == .increased ? store.palette.ink : .ppTextSecondary
    }

    private var discoveryPrice: some View {
        VStack(alignment: .leading, spacing: store.isHomePresentation ? 1 : 2) {
            if let price = store.model.price {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: store.isHomePresentation ? 2 : 4) {
                        discoveryAmount(price)
                        discoveryCurrency
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading, spacing: 0) {
                        discoveryAmount(price)
                        discoveryCurrency
                    }
                }
            } else {
                Text(displayPrice)
                    .font(
                        .custom(
                            "Beiruti-Bold",
                            size: store.isHomePresentation ? 22 : 25,
                            relativeTo: .title2
                        )
                    )
                    .foregroundStyle(store.palette.ink)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                    .multilineTextAlignment(.leading)
            }
            discoverySupportingPriceDetails
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var discoveryPrimaryPriceCluster: some View {
        if let price = store.model.price {
            HStack(alignment: .firstTextBaseline, spacing: store.isHomePresentation ? 2 : 4) {
                discoveryAmount(price)
                discoveryCurrency
            }
        } else {
            Text(displayPrice)
                .font(
                    .custom(
                        "Beiruti-Bold",
                        size: store.isHomePresentation ? 22 : 25,
                        relativeTo: .title2
                    )
                )
                .foregroundStyle(store.palette.ink)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                .multilineTextAlignment(.leading)
        }
    }

    @ViewBuilder
    private var discoverySupportingPriceDetails: some View {
        let original = store.model.originalPrice
        let inlineDiscount = store.discountStyle == .inline ? discoveryText(store.model.discountText) : nil
        if original != nil || inlineDiscount != nil {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if let original {
                    Text(discoveryFormattedPrice(original))
                        .font(.custom("Beiruti-Medium", size: store.isHomePresentation ? 12 : 13, relativeTo: .caption))
                        .foregroundStyle(discoverySecondaryInk)
                        .strikethrough()
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                }
                if let inlineDiscount {
                    PPDiscountBadge(localizedText: inlineDiscount, style: .inline)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func discoveryAmount(_ price: Decimal) -> some View {
        Text(HomeModelAdapter.isolated(discoveryFormattedNumber(price)))
            .font(
                .custom(
                    "Beiruti-Bold",
                    size: store.isHomePresentation
                        ? (isAdsMode ? 19 : 22)
                        : (isAdsMode ? 27 : 25),
                    relativeTo: .title2
                )
            )
            .foregroundStyle(store.palette.ink)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var discoveryCurrency: some View {
        Text(HomeModelAdapter.isolated(normalizedCurrency))
            .font(.custom("Beiruti-Bold", size: store.isHomePresentation ? 10.5 : 12, relativeTo: .caption))
            .foregroundStyle(discoverySecondaryInk)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func discoveryFormattedNumber(_ value: Decimal) -> String {
        PPUniversalPriceNumber.format(value, arabic: store.isRightToLeft)
    }

    private func discoveryFormattedPrice(_ value: Decimal) -> String {
        let amount = HomeModelAdapter.isolated(discoveryFormattedNumber(value))
        let currency = HomeModelAdapter.isolated(normalizedCurrency)
        return store.isRightToLeft ? "\(amount) \(currency)" : "\(currency) \(amount)"
    }

    private func discoveryText(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }

    @ViewBuilder
    private func legacyCardLayout(size: CGSize) -> some View {
        let focusAvailableWidth = max(220, size.width - 8)
        let focusPreferredRatio = min(
            max(store.model.preferredAspectRatio, 0.74),
            0.88
        )
        let focusPreferredHeight = focusAvailableWidth * focusPreferredRatio
        let focusMaximumFraction: CGFloat = dynamicTypeSize.isAccessibilitySize
            ? 0.48
            : 0.55
        let focusMaximumHeight = max(228, size.height * focusMaximumFraction)
        let focusMediaHeight = min(
            max(228, focusPreferredHeight),
            focusMaximumHeight
        )
        let card = Group {
            if store.layout == .focus {
                VStack(spacing: 0) {
                    cardTapMedia
                        .frame(maxWidth: .infinity)
                        .frame(height: focusMediaHeight)
                    focusInformation
                        .layoutPriority(1)
                        .padding(.horizontal, 14)
                        .padding(
                            .top,
                            dynamicTypeSize.isAccessibilitySize ? 14 : 12
                        )
                        .padding(
                            .bottom,
                            dynamicTypeSize.isAccessibilitySize ? 14 : 12
                        )
                }
                .padding(
                    .horizontal,
                    store.model.prefersEdgeToEdgeMedia ? 0 : 4
                )
                .padding(
                    .top,
                    store.model.prefersEdgeToEdgeMedia ? 0 : 4
                )
                .padding(.bottom, 4)
            } else if store.layout.isHorizontal && !dynamicTypeSize.isAccessibilitySize {
                HStack(spacing: 11) {
                    cardTapMedia
                        .frame(
                            width: min(
                                store.layout == .fullWidth ? 148 : 134,
                                max(112, size.width * 0.35)
                            )
                        )
                        .frame(maxHeight: .infinity)
                    information
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .padding(9)
            } else {
                VStack(spacing: 0) {
                    cardTapMedia
                        .frame(
                            maxWidth: .infinity,
                            minHeight: store.isHomePresentation && !store.isContextFocused ? homeMediaHeight : nil,
                            maxHeight: store.isHomePresentation && !store.isContextFocused ? homeMediaHeight : .infinity
                        )
                        .modifier(
                            PPUniversalHomeShelfMediaSettle(
                                state: homeShelfEntrance
                            )
                        )
                    if store.isHomePresentation {
                        homeVerticalInformation
                            .frame(
                                maxWidth: .infinity,
                                maxHeight: store.isContextFocused ? nil : .infinity,
                                alignment: .top
                            )
                            .padding(.horizontal, 8)
                            .padding(.top, 6)
                            .padding(.bottom, 8)
                            .modifier(
                                PPUniversalHomeShelfInformationDock(
                                    state: homeShelfEntrance
                                )
                            )
                    } else {
                        bottomAnchoredInformation
                            .frame(
                                maxWidth: .infinity,
                                maxHeight: store.isContextFocused ? nil : .infinity,
                                alignment: .bottomLeading
                            )
                            .padding(.horizontal, 12)
                            .padding(.vertical, 12)
                    }
                }
                .padding(
                    .horizontal,
                    store.model.prefersEdgeToEdgeMedia ? 0 : (store.isHomePresentation ? 3 : 4)
                )
                .padding(
                    .top,
                    store.model.prefersEdgeToEdgeMedia ? 0 : (store.isHomePresentation ? 3 : 4)
                )
                .padding(.bottom, store.isHomePresentation ? 2 : 4)
            }
        }

        decoratedCard(card, size: size)
    }

    @ViewBuilder
    private var cardTapMedia: some View {
        media
    }

    /// Every non-skeleton card exposes its passive information and media as
    /// detail-navigation surfaces. Action controls remain siblings outside
    /// these targets, so cart, favorite, owner and video buttons keep ownership.
    private var usesScopedCardTap: Bool {
        !store.model.isSkeleton
    }

    @ViewBuilder
    private func scopedCardNavigationTarget<Content: View>(
        _ content: Content
    ) -> some View {
        if usesScopedCardTap {
            content
                .contentShape(Rectangle())
                .onTapGesture {
                    store.tapCard()
                }
                .accessibilityAddTraits(.isButton)
                .accessibilityAction {
                    store.tapCard()
                }
        } else {
            content
        }
    }

    @ViewBuilder
    private func decoratedCard<Content: View>(
        _ card: Content,
        size: CGSize? = nil
    ) -> some View {
        let decorated = ZStack {
            // Keep card navigation underneath the real controls for every host.
            // A card-wide onTapGesture above this hierarchy also receives taps
            // intended for nested CTA/stepper Buttons (notably the quantity +).
            // This background target handles only otherwise-unclaimed card
            // surface taps; cart, favorite, save and provider Buttons keep their
            // own action ownership.
            Button(action: store.tapCard) {
                cardShape.fill(Color.clear)
                    .contentShape(cardShape)
            }
            .buttonStyle(.plain)
            .accessibilityHidden(true)

            card
        }
            .frame(width: size?.width, height: size?.height, alignment: .top)
            .background(cardShape.fill(cardSurface))
            .clipShape(cardShape)
            .overlay(cardBorder.allowsHitTesting(false))
            .scaleEffect(
                store.isHighlighted && !reduceMotion ? 0.98 : 1
            )
            .opacity(store.isHighlighted ? 0.96 : 1)
            .animation(
                reduceMotion
                    ? .easeOut(duration: 0.08)
                    : .spring(response: 0.26, dampingFraction: 0.84),
                value: store.isHighlighted
            )
            .contentShape(cardShape)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(store.model.title)
            .accessibilityAddTraits(
                store.isSelected ? [.isSelected] : []
            )
            .accessibilityAddTraits(usesScopedCardTap ? [] : .isButton)
            .accessibilityAction {
                store.tapCard()
            }

        decorated
    }

    private var media: some View {
        store.palette.groupedSurface
            .overlay(alignment: .center) {
                Group {
                    if store.isVideoPlaying {
                        mediaContent
                    } else {
                        scopedCardNavigationTarget(mediaContent)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            }
            .overlay(alignment: .center) {
                mediaOverlay
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            }
        .clipShape(imageShape)
        .overlay(
            imageShape.strokeBorder(
                colorScheme == .dark ? store.palette.diffColor.opacity(0.12) : Color.clear,
                lineWidth: 0.75
            )
        )
        .clipped()
        .accessibilityElement(children: .contain)
    }

    private var mediaContent: some View {
        ZStack(alignment: .center) {
            Color.clear
            if store.model.imageURL == nil && store.model.videoURL == nil {
                emptyMedia
            } else {
                let artwork = PPUniversalImageRepresentable(
                    references: store.uiReferences,
                    signature: store.imageSignature,
                    imageURL: store.model.imageURL?.absoluteString,
                    cacheKey: store.model.id,
                    placeholder: store.imagePlaceholder,
                    placeholderSystemImage: store.model.placeholderSystemImage,
                    topCornerRadius: imageTopRadius,
                    bottomCornerRadius: imageBottomRadius,
                    usesAspectFitContainment:
                        isAdsMode ? false : (isProductImagePresentation ? true : store.isHomePresentation),
                    contained:
                        !isAdsMode &&
                        store.model.prefersContainedImage &&
                        !shouldFillMediaImage,
                    fillsEmptyAreaWithImageBackground:
                        !isAdsMode &&
                        !isProductImagePresentation &&
                        !store.isHomePresentation &&
                        store.model.prefersContainedImage &&
                        !shouldFillMediaImage,
                    focusesPetFace: !isProductImagePresentation && !store.isHomePresentation && mediaFocusesPetFace,
                    adaptiveProductMedia: isProductImagePresentation && !isAdsMode,
                    imageLoader: store.imageLoader
                )
                if isHomeFeedShelf {
                    GeometryReader { canvas in
                        artwork
                            .frame(width: canvas.size.width, height: canvas.size.height)
                            .clipped()
                    }
                    .padding((isProductImagePresentation || isAdsMode) ? 0 : mediaContentInset)
                } else {
                    artwork
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                        .padding((isProductImagePresentation || isAdsMode) ? 0 : mediaContentInset)
                }
            }

            if store.isVideoPlaying, let player = store.player {
                VideoPlayer(player: player)
                    .transition(.opacity)
            }

            LinearGradient(
                colors: [
                    .clear,
                    .black.opacity(colorScheme == .dark ? 0.08 : 0.025)
                ],
                startPoint: .center,
                endPoint: .bottom
            )
            .allowsHitTesting(false)
        }
    }

    private var mediaFocusesPetFace: Bool {
        store.context.isAdvertisement || store.isSuggestionsAd || store.context == .adopt
    }

    private var emptyMedia: some View {
        ZStack {
            store.palette.groupedSurface

            if store.model.placeholderImageName != nil,
               let image = store.imagePlaceholder {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .padding(22)
                    .opacity(0.72)
                    .accessibilityHidden(true)
            } else {
                Image(systemName: store.model.placeholderSystemImage)
                    .font(.system(size: 28, weight: .semibold))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(store.palette.primary.opacity(0.48))
                    .accessibilityHidden(true)
            }
        }
    }

    private var mediaOverlay: some View {
        ZStack {
            VStack(spacing: 0) {
                HStack(alignment: .top, spacing: 6) {
                    if store.canShowFavorite {
                        favoriteControl
                    }
                    Spacer(minLength: 0)
                    if store.showsOwnerMenu {
                        ownerMenu
                    }
                }
                .padding(.top, PPUniversalCardMetrics.utilityCornerInset)
                .padding(.horizontal, PPUniversalCardMetrics.utilityCornerInset)

                Spacer(minLength: 0)

                VStack(alignment: .trailing, spacing: 4) {
                    if hasMediaNotices {
                        mediaNoticeRow
                    }
                    if showsMediaMeasurement,
                       let text = discoveryText(productAvailability?.metaText),
                       let symbol = productAvailability?.metaSystemImage {
                        PPUniversalMediaMeasurementBadge(text: text, symbol: symbol)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                            .allowsHitTesting(false)
                    }
                }
                .padding(
                    store.isHomePresentation
                        ? HomeVisualTokens.productDiscountInset
                        : 6
                )
            }

            if store.model.videoURL != nil && !store.isVideoPlaying {
                mediaPlayControl
            }
        }
    }

    private var mediaNoticeRow: some View {
        HStack(alignment: .bottom, spacing: 6) {
            if let badge = store.model.badgeText,
               !badge.isEmpty {
                PPUniversalPill(
                    text: badge,
                    foreground: .white,
                    background: semanticAccent,
                    border: semanticAccent.opacity(0.3)
                )
            }
            if let reason = store.model.reasonText,
               !reason.isEmpty {
                PPUniversalPill(
                    text: reason,
                    systemImage: "eye.slash.fill",
                    foreground: .white,
                    background: .black.opacity(0.66),
                    border: store.palette.diffColor.opacity(0.22)
                )
            }
            Spacer(minLength: 0)
            if store.discountStyle == .badge,
               let discount = store.model.discountText,
               !discount.isEmpty {
                PPDiscountBadge(localizedText: discount)
                    .scaleEffect(
                        store.isHomePresentation
                            ? HomeVisualTokens.productDiscountVisualScale
                            : 1,
                        anchor: .bottomTrailing
                    )
            }
        }
    }

    private var mediaPlayControl: some View {
        Button {
            PPUniversalHaptics.medium()
            store.tapVideo()
        } label: {
            Image(systemName: "play.fill")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(.ultraThinMaterial, in: Circle())
                .overlay(
                    Circle().stroke(.white.opacity(0.28), lineWidth: 0.75)
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            PPUniversalCardStore.localized(
                "play_video",
                fallback: "Play video"
            )
        )
        .accessibilityAddTraits(.isButton)
    }

    private var information: some View {
        VStack(alignment: .leading, spacing: 0) {
            scopedCardNavigationTarget(
                VStack(alignment: .leading, spacing: 0) {
                    Spacer()
                        .frame(height: 6)
                    titleContent
                    subtitleContent

                    if hasPrice {
                        priceRow
                            .padding(.top, store.model.subtitle == nil ? 4 : 2)
                    }

                    if hasBottomBadges {
                        bottomBadgesRow
                            .padding(.top, 6)
                    }
                }
            )

            if !isAdsMode {
                Spacer(minLength: store.layout.isHorizontal ? 6 : 5)

                if store.model.usesQuantityControl || store.context.isAdvertisement || store.context.isServiceLike {
                    if !store.isNearbyAdsSection && !store.isContextFocused {
                        bottomCTA
                            .padding(.bottom, 2)
                    }
                } else {
                    detailsFooter
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: isAdsMode ? nil : .infinity)
    }

    private var bottomAnchoredInformation: some View {
        VStack(alignment: .leading, spacing: 0) {
            scopedCardNavigationTarget(
                VStack(alignment: .leading, spacing: 0) {
                    titleContent
                    subtitleContent

                    if hasPrice {
                        priceRow
                            .padding(.top, store.model.subtitle == nil ? 5 : 3)
                    }
                }
            )

            if showsBottomCTA && !store.isContextFocused && !isAdsMode {
                if !store.model.usesQuantityControl {
                    Spacer(minLength: 8)
                }
                bottomCTA
                    .padding(.top, store.model.usesQuantityControl ? 4 : 0)
                    .padding(.bottom, 8)
            }

            if hasBottomBadges {
                scopedCardNavigationTarget(bottomBadgesRow)
                    .padding(.top, 8)
                    .padding(.bottom, 2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: store.isContextFocused ? nil : .infinity, alignment: .bottomLeading)
    }

    /// Focus is an editorial spotlight, not a stretched list row. Media owns
    /// the upper field while the complete action stack stays dense below it.
    private var focusInformation: some View {
        VStack(alignment: .leading, spacing: 0) {
            scopedCardNavigationTarget(
                VStack(alignment: .leading, spacing: 0) {
                    titleContent
                    subtitleContent

                    if hasPrice {
                        priceRow
                            .padding(.top, store.model.subtitle == nil ? 7 : 5)
                    }
                }
            )

            if !isAdsMode {
                if store.model.usesQuantityControl ||
                    store.context.isAdvertisement ||
                    store.context.isServiceLike {
                    if !store.isNearbyAdsSection && !store.isContextFocused {
                        bottomCTA
                            .padding(.top, 8)
                            .padding(.bottom, hasBottomBadges ? 0 : 2)
                    }
                } else {
                    detailsFooter
                        .padding(.top, 8)
                        .padding(.bottom, hasBottomBadges ? 0 : 2)
                }
            }

            Spacer(minLength: dynamicTypeSize.isAccessibilitySize ? 12 : 8)

            if hasBottomBadges {
                scopedCardNavigationTarget(bottomBadgesRow)
                    .padding(.bottom, 2)
            }
        }
        .frame(
            maxWidth: .infinity,
            maxHeight: .infinity,
            alignment: .topLeading
        )
    }

    private var hasHomeMetadata: Bool {
        if let availability = productAvailability {
            if !availability.text.isEmpty || (!showsMediaMeasurement && availability.metaText?.isEmpty == false) {
                return true
            }
        }
        if let variant = store.model.variantInfoText, !variant.isEmpty {
            return true
        }
        if store.model.gender != nil {
            return true
        }
        if let badge = store.model.badgeText, !badge.isEmpty {
            return true
        }
        return false
    }

    /// Keep product information compact above one full-width action. Add,
    /// progress and quantity states use the same control footprint.
    private var homeVerticalInformation: some View {
        VStack(alignment: .leading, spacing: 6) {
            VStack(alignment: .leading, spacing: 4) {
                scopedCardNavigationTarget(
                    VStack(alignment: .leading, spacing: 1.5) {
                        titleContent
                            .frame(minHeight: isAdsMode ? homeTitleMinimumHeight : nil, alignment: .topLeading)
                        subtitleContent
                        if hasPrice {
                            homePriceRow
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityElement(children: .combine)
                )
                if !isAdsMode && hasHomeMetadata {
                    scopedCardNavigationTarget(homeMetadata)
                }
            }
            .homeProductInformationRegion(.commerceBody, enabled: !isAdsMode)

            if isAdsMode { Spacer(minLength: 0) }

            if !isAdsMode {
                if showsBottomCTA && !store.isContextFocused {
                    Spacer(minLength: 2)
                    primaryAction
                }
            } else {
                HStack(alignment: .bottom, spacing: 4) {
                    scopedCardNavigationTarget(homeMetadata)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if showsBottomCTA && !store.isContextFocused {
                        homeCompactAction
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: store.isContextFocused ? nil : .infinity, alignment: .leading)
        .homeProductInformationMeasurement(enabled: !isAdsMode)
    }

    private var homePriceRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                homeCurrentPrice
                homeOriginalPrice
            }
            VStack(alignment: .leading, spacing: 1.5) {
                homeCurrentPrice
                homeOriginalPrice
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var homeCurrentPrice: some View {
        Text(displayPrice)
            .font(.custom("Beiruti-Bold", size: store.isHomePresentation ? 18 : 20, relativeTo: store.isHomePresentation ? .body : .title3))
            .foregroundStyle(store.palette.ink)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var homeOriginalPrice: some View {
        if let originalPrice = store.model.originalPrice {
            Text(formattedPrice(originalPrice))
                .font(.custom("Beiruti-Medium", size: store.isHomePresentation ? 12 : 12, relativeTo: .caption))
                .strikethrough()
                .foregroundStyle(store.palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var homeAvailabilityAndOptionsRow: some View {
        let availabilityText = discoveryText(productAvailability?.text)
        let variantText = discoveryText(store.model.variantInfoText)
        let metaText = showsMediaMeasurement ? nil : discoveryText(productAvailability?.metaText)

        if availabilityText != nil || variantText != nil || metaText != nil {
            VStack(alignment: .leading, spacing: isHomeFeedShelf ? 2 : 3) {
                commerceAvailabilityLine

                if let variant = variantText {
                    discoveryFact(
                        variant,
                        symbol: discoveryText(store.model.variantInfoIconName) ?? "square.2.layers.3d",
                        color: store.palette.secondaryInk
                    )
                }

                commerceMetadataLine
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
    }

    private var homeMetadata: some View {
        bottomBadgesRow
            .fixedSize(horizontal: false, vertical: true)
    }

    private var homeCompactAction: some View {
        Button {
            PPUniversalHaptics.light()
            // This preserves authentication, exact-variant selection, stock
            // notifications and the delegate-owned add success confirmation.
            store.handlePrimaryAction()
        } label: {
            Group {
                if store.isNotifyInFlight || store.isSavedForLaterMoveInFlight {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Image(systemName: homeCompactActionIcon)
                        .font(.system(size: store.isHomePresentation ? 15 : 17, weight: .semibold))
                }
            }
            .foregroundStyle(store.notifySucceeded ? store.palette.success : store.palette.ink)
            .frame(
                width: store.isHomePresentation ? 38 : 44,
                height: store.isHomePresentation ? 38 : 44
            )
            .background(
                store.palette.groupedSurface,
                in: RoundedRectangle(
                    cornerRadius: store.isHomePresentation ? 10 : 12,
                    style: .continuous
                )
            )
            .overlay {
                RoundedRectangle(
                    cornerRadius: store.isHomePresentation ? 10 : 12,
                    style: .continuous
                )
                .strokeBorder(Color(uiColor: .separator).opacity(0.45), lineWidth: 0.5)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PPUniversalScaleButtonStyle())
        .disabled(store.isNotifyInFlight || store.isSavedForLaterActionBlocked)
        .accessibilityLabel(primaryActionTitle)
        .accessibilityValue(store.quantity > 0 ? cartQuantityAccessibilityValue(store.quantity) : "")
        .accessibilityHint(store.requiresVariantSelection
            ? PPAccessoryViewerL10n.text("accessory_view_options_title") : "")
    }

    private var homeCompactActionIcon: String {
        if store.model.usesQuantityControl {
            return !store.requiresVariantSelection && store.isOutOfStock
                ? primaryActionIcon
                : "plus"
        }
        return "arrow.forward"
    }

    private var titleContent: some View {
        Text(store.model.title)
            .font(
                .custom(
                    "Beiruti-Bold",
                    size: store.isHomePresentation
                        ? 15
                        : (store.layout == .focus
                            ? 18
                            : (store.layout.isHorizontal ? 17 : 15.5)),
                    relativeTo: .headline
                )
            )
            .foregroundStyle(store.palette.ink)
            .lineLimit(
                dynamicTypeSize.isAccessibilitySize
                    ? nil
                    : (store.layout == .focus ? 3 : 2)
            )
            .multilineTextAlignment(.leading)
            .minimumScaleFactor(1.0)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel(store.model.title)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private var subtitleContent: some View {
        if let subtitle = store.model.subtitle,
           !subtitle.isEmpty,
           !usesCompressedAccessibilityLayout {
            if store.context.isAdvertisement || store.isSuggestionsAd {
                let isPlaceholder = (subtitle == PPUniversalCardStore.localized("ad_no_location_placeholder", fallback: "Location not specified"))
                HStack(spacing: 4) {
                    Image(systemName: isPlaceholder ? "mappin.slash" : "mappin.and.ellipse")
                        .font(.system(size: store.isHomePresentation ? 10.5 : 11, weight: .bold))
                        .foregroundColor(isPlaceholder ? Color(uiColor: .secondaryLabel) : semanticAccent)

                    Text(isPlaceholder ? subtitle : "\(PPUniversalCardStore.localized("location", fallback: "Location")): \(subtitle)")
                        .font(
                            .custom(
                                "Beiruti-Medium",
                                size: store.isHomePresentation ? 12 : (store.layout.isHorizontal ? 13 : 12),
                                relativeTo: .subheadline
                            )
                        )
                        .foregroundColor(isPlaceholder ? Color(uiColor: .secondaryLabel) : store.palette.secondaryInk)
                        .lineLimit(
                            store.isHomePresentation
                                ? 1
                                : (dynamicTypeSize.isAccessibilitySize ? nil : 2)
                        )
                        .multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, store.isHomePresentation ? 2 : 5)
            } else {
                Text(subtitle)
                    .font(
                        .custom(
                            "Beiruti-Medium",
                            size: store.isHomePresentation ? 12 : (store.layout.isHorizontal ? 14 : 13),
                            relativeTo: .subheadline
                        )
                    )
                    .foregroundStyle(store.palette.secondaryInk)
                    .lineLimit(store.isNovaPresentation ? 2 : (dynamicTypeSize.isAccessibilitySize ? nil : 2))
                    .truncationMode(.tail)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, store.isHomePresentation ? 2 : 5)
            }
        }
    }

    private var priceRow: some View {
        HStack(
            alignment: .firstTextBaseline,
            spacing: store.isHomePresentation
                ? HomeVisualTokens.productPriceRowSpacing
                : 5
        ) {
            if let price = store.model.price {
                Text(formattedNumber(price))
                    .font(
                        .custom(
                            "Beiruti-Black",
                            size: priceFontSize,
                            relativeTo: .title3
                        )
                    )
                    .foregroundStyle(priceForeground)
                    .lineLimit(1)
                    .minimumScaleFactor(0.92)

                Text(normalizedCurrency)
                    .font(
                        .custom(
                            "Beiruti-Bold",
                            size: 11.5,
                            relativeTo: .caption
                        )
                    )
                    .foregroundStyle(priceCurrencyForeground)
                    .lineLimit(1)
            } else {
                Text(displayPrice)
                    .font(
                        .custom(
                            "Beiruti-Black",
                            size: priceFontSize,
                            relativeTo: .title3
                        )
                    )
                    .foregroundStyle(priceForeground)
                    .lineLimit(1)
                    .minimumScaleFactor(0.88)
            }

            if let originalPrice = store.model.originalPrice {
                Text(formattedPrice(originalPrice))
                    .font(
                        .custom(
                            "Beiruti-Medium",
                            size: store.isHomePresentation ? 12 : 17,
                            relativeTo: .caption
                        )
                    )
                    .strikethrough()
                    .foregroundStyle(Color.ppTextTertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }

            Spacer(minLength: 0)

            if store.discountStyle == .inline,
               let discount = store.model.discountText,
               !discount.isEmpty {
                PPDiscountBadge(
                    localizedText: discount,
                    style: .inline
                )
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var priceForeground: Color {
        store.palette.ink
    }

    private var priceCurrencyForeground: Color {
        store.palette.secondaryInk
    }

    private var priceFontSize: CGFloat {
        if store.isHomePresentation {
            return (store.context.isAdvertisement || store.isSuggestionsAd) ? 19 : 18
        }
        let baseSize: CGFloat = store.layout.isHorizontal ? 24 : 22
        return (store.context.isAdvertisement || store.isSuggestionsAd) ? (baseSize + 4) : baseSize
    }

    private var detailsFooter: some View {
        HStack(spacing: detailsFooterSpacing) {
            if let availability = store.model.availability,
               !usesCompressedAccessibilityLayout,
               !showsMediaMeasurement || !availability.text.isEmpty {
                compactMetadata(availability)
            }

            detailsFooterGap

            if store.isSuggestionsAd {
                let location = store.viewModel?.location ?? ""
                if !location.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    HStack(spacing: 4) {
                        Image(systemName: "mappin.and.ellipse")
                            .font(.system(size: 11, weight: .semibold))
                        Text(location)
                            .font(
                                .custom(
                                    "Beiruti-Bold",
                                    size: 12.5,
                                    relativeTo: .callout
                                )
                            )
                            .lineLimit(1)
                    }
                    .foregroundStyle(store.palette.secondaryInk)
                } else {
                    HStack(spacing: 4) {
                        Image(systemName: "mappin.slash")
                            .font(.system(size: 11, weight: .semibold))
                        Text(PPUniversalCardStore.localized("ad_no_location_placeholder", fallback: "Location not specified"))
                            .font(
                                .custom(
                                    "Beiruti-Bold",
                                    size: 12.5,
                                    relativeTo: .callout
                                )
                            )
                            .lineLimit(1)
                    }
                    .foregroundStyle(Color(uiColor: .secondaryLabel))
                }
            } else if showsBottomCTA {
                detailsAction
            }
        }
        .frame(minHeight: 34)
    }

    @ViewBuilder
    private var bottomCTA: some View {
        if showsBottomCTA && !isAdsMode {
            if usesPrimaryActionForBottomStack {
                if !store.isNearbyAdsSection {
                    primaryAction
                }
            } else {
                detailsAction
            }
        }
    }

    private var showsBottomCTA: Bool {
        if isAdsMode {
            return false
        }
        return usesPrimaryActionForBottomStack
            ? !store.isNearbyAdsSection
            : true
    }

    private var usesPrimaryActionForBottomStack: Bool {
        store.model.usesQuantityControl ||
            store.context.isAdvertisement ||
            store.isSuggestionsAd ||
            store.context == .savedForLater
    }

    private var detailsAction: some View {
        Button {
            PPUniversalHaptics.light()
            store.handlePrimaryAction()
        } label: {
            Group {
                if store.context.isServiceLike || store.context == .adopt {
                    HStack(spacing: 7) {
                        Text(primaryActionTitle)
                            .font(
                                .custom(
                                    "Beiruti-Bold",
                                    size: 14,
                                    relativeTo: .callout
                                )
                            )
                            .lineLimit(1)
                            .minimumScaleFactor(0.76)
                        
                        detailsArrow
                    }
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: standardActionHeight)
                    .background(adsModeCTAGradient, in: actionShape)
                    .overlay(
                        actionShape.stroke(Color.white.opacity(colorScheme == .dark ? 0.16 : 0.12), lineWidth: 0.75)
                    )
                } else if store.layout.isHorizontal {
                    HStack(spacing: 5) {
                        Text(primaryActionTitle)
                            .font(
                                .custom(
                                    "Beiruti-Bold",
                                    size: 12.5,
                                    relativeTo: .callout
                                )
                            )
                            .lineLimit(1)

                        detailsArrow
                    }
                    .padding(.horizontal, 10)
                    .frame(minHeight: 34)
                    .background(
                        store.palette.primary.opacity(
                            colorScheme == .dark ? 0.16 : 0.075
                        ),
                        in: Capsule()
                    )
                } else {
                    detailsArrow
                        .frame(
                            width: detailsActionCircleSize,
                            height: detailsActionCircleSize
                        )
                        .background(detailsActionCircleFill, in: Circle())
                        .overlay {
                            Circle()
                                .stroke(detailsActionCircleStroke, lineWidth: 0.8)
                        }
                        .contentShape(Circle())
                }
            }
            .foregroundStyle(detailsActionForeground)
            .frame(minWidth: 44, minHeight: 44)
        }
        .buttonStyle(PPUniversalScaleButtonStyle())
        .accessibilityLabel(primaryActionTitle)
    }

    private var detailsActionForeground: Color {
        if isAdAction || store.context.isServiceLike || store.context == .adopt {
            return .white
        }
        return store.palette.primary
    }

    private var detailsActionCircleSize: CGFloat {
        store.model.prefersNavigationChevron ? 38 : 34
    }

    private var detailsActionCircleFill: Color {
        let emphasized = store.model.prefersNavigationChevron
        let opacity: Double

        if emphasized {
            opacity = colorScheme == .dark ? 0.22 : 0.12
        } else {
            opacity = colorScheme == .dark ? 0.16 : 0.075
        }

        return store.palette.primary.opacity(opacity)
    }

    private var detailsActionCircleStroke: Color {
        guard store.model.prefersNavigationChevron else { return Color.clear }

        return store.palette.primary.opacity(colorScheme == .dark ? 0.28 : 0.20)
    }

    @ViewBuilder
    private var detailsFooterGap: some View {
        if store.context.isAdvertisement || store.isSuggestionsAd {
            Color.clear.frame(width: 2)
        } else {
            Spacer(minLength: 4)
        }
    }

    private var detailsFooterSpacing: CGFloat {
        store.context.isAdvertisement || store.isSuggestionsAd ? 4 : 7
    }

    private var detailsArrow: some View {
        Image(
            systemName: store.model.prefersNavigationChevron
                ? "chevron.forward"
                : (store.isRightToLeft
                    ? "arrow.up.left"
                    : "arrow.up.right")
        )
        .font(.system(size: 10.5, weight: .bold))
    }

    private func compactMetadata(
        _ availability: PPUniversalAvailability
    ) -> some View {
        let metadata = showsMediaMeasurement ? nil : availability.metaText.flatMap {
            $0.isEmpty ? nil : $0
        }
        let text = metadata ?? availability.text
        let foreground = metadata != nil
            ? metaForeground(availability)
            : availabilityForeground(availability.tone)

        return PPUniversalPill(
            text: text,
            systemImage: metadata != nil
                ? availability.metaSystemImage
                : nil,
            foreground: foreground,
            background: metadataPillBackground(
                foreground,
                darkOpacity: 0.16,
                lightOpacity: 0.09
            ),
            border: metadataPillBorder(
                foreground,
                semanticOpacity: 0.14
            ),
            calm: store.context.isCatalogCommerce
        )
    }

    @ViewBuilder
    private var primaryAction: some View {
        Group {
            if store.context != .savedForLater &&
                store.model.usesQuantityControl && !store.isOutOfStock &&
                !store.requiresVariantSelection {
                animatedCartAction
            } else {
                standardPrimaryAction
            }
        }
        .frame(minWidth: isHomeFeedShelf ? 0 : nil,
               maxWidth: (isHomeFeedShelf || isProductCommercePresentation || isCareMedicine) ? .infinity : nil, alignment: .trailing)
    }

    private var animatedCartAction: some View {
        PPUniversalCartControl(
            quantity: store.quantity,
            canIncrease: store.canIncreaseQuantity,
            phase: store.cartPhase,
            height: homeCartActionHeight,
            cornerRadius: usesProductCardActionStyle ? PPUniversalCardMetrics.actionCornerRadius : 16,
            quantityValue: cartQuantityAccessibilityValue,
            add: { store.addFirstQuantityFromAnimatedControl() },
            increase: { store.changeQuantity(by: 1) },
            decrease: { store.changeQuantity(by: -1) },
            clearConfirmation: { store.clearConfirmation($0) }
        )
        .id(store.model.id)
        .disabled(store.model.isSkeleton)
        .frame(maxWidth: .infinity)
    }

    private var stockAlertSaved: Bool {
        store.context != .savedForLater && !store.requiresVariantSelection &&
            store.isOutOfStock && store.notifySucceeded
    }

    private var savedActionTint: Color {
        // Match the saved-items section without changing shopping controls elsewhere.
        colorScheme == .dark
            ? Color(red: 0.48, green: 0.83, blue: 0.78)
            : Color(red: 0.10, green: 0.39, blue: 0.36)
    }

    private var commerceActionLabel: some View {
        PPUniversalActionLabel(
            title: primaryActionTitle,
            symbol: primaryActionIcon,
            height: homeCartActionHeight,
            busy: store.isNotifyInFlight || store.isSavedForLaterMoveInFlight,
            filled: store.requiresVariantSelection,
            success: stockAlertSaved,
            savedTint: store.context == .savedForLater ? savedActionTint : nil
        )
        .frame(height: homeCartActionHeight)
    }

    private var standardPrimaryAction: some View {
        Button {
            PPUniversalHaptics.medium()
            store.handlePrimaryAction()
        } label: {
            if usesProductCardActionStyle {
                commerceActionLabel
            } else {
                standardPrimaryActionLabel
            }
        }
        .buttonStyle(PPUniversalScaleButtonStyle(
            isProductCart: usesProductCardActionStyle
        ))
        .disabled(store.model.isSkeleton || store.cartPhase.pending || store.isNotifyInFlight || stockAlertSaved ||
                  store.isSavedForLaterMoveInFlight || store.isSavedForLaterActionBlocked)
        .accessibilityLabel(primaryActionTitle)
        .accessibilityHint(store.requiresVariantSelection
            ? PPAccessoryViewerL10n.text("accessory_view_options_title") : "")
    }

    private var standardPrimaryActionLabel: some View {
        HStack(spacing: 7) {
                if store.isNotifyInFlight || store.isSavedForLaterMoveInFlight {
                    ProgressView()
                        .controlSize(.small)
                        .tint(primaryActionForeground)
                } else {
                    Image(systemName: primaryActionIcon)
                        .font(.system(size: 13, weight: .bold))
                }
                Text(primaryActionTitle)
                    .font(
                        .custom(
                            "Beiruti-Bold",
                            size: 14,
                            relativeTo: .callout
                        )
                    )
                    .lineLimit(1)
                    .minimumScaleFactor(0.76)
            }
            .foregroundStyle(primaryActionForeground)
            .frame(maxWidth: .infinity)
            .frame(
                minHeight: standardActionVisualHeight,
                maxHeight: store.isHomePresentation ? standardActionVisualHeight : nil
            )
            .background(
                primaryActionBackground
                    .clipShape(actionShape)
            )
            .overlay(
                actionShape.stroke(primaryActionBorder, lineWidth: 0.75)
            )
            .frame(
                minHeight: standardActionHeight,
                maxHeight: store.isHomePresentation ? standardActionHeight : nil
            )
            .contentShape(Rectangle())
    }

    private func cartQuantityAccessibilityValue(
        _ quantity: Int
    ) -> String {
        let format = PPUniversalCardStore.localized(
            "a11y_cell_qty_in_cart_format",
            fallback: "%ld in cart"
        )
        let locale = Locale(
            identifier: store.isRightToLeft ? "ar" : "en"
        )
        return String(
            format: format,
            locale: locale,
            quantity
        )
    }

    private var hasBottomBadges: Bool {
        if let badge = store.model.badgeText, !badge.isEmpty { return true }
        if let variantInfo = store.model.variantInfoText, !variantInfo.isEmpty { return true }
        let availability = store.model.availability
        let hasAvailability =
            availability?.text.isEmpty == false ||
            (!showsMediaMeasurement && availability?.metaText?.isEmpty == false)
        return store.model.gender != nil ||
            (hasAvailability && !usesCompressedAccessibilityLayout)
    }

    /// Adaptive Editorial Ledger: facts are presented as readable information,
    /// not a collection of decorative pills. Each value retains its semantic tone
    /// and optional fields collapse without leaving empty slots.
    private var bottomBadgesRow: some View {
        let availability = store.model.availability
        let meta = !showsMediaMeasurement && !usesCompressedAccessibilityLayout
            ? discoveryText(availability?.metaText) : nil
        let status = !usesCompressedAccessibilityLayout
            ? discoveryText(availability?.text) : nil
        let variant = discoveryText(store.model.variantInfoText)
        let gender = store.model.gender.map(genderTitle)
        let badge = discoveryText(store.model.badgeText)

        let facts = VStack(alignment: .leading, spacing: 5) {
            if let status, let availability {
                ledgerFact(
                    status,
                    symbol: commerceAvailabilitySymbol(availability.tone),
                    color: availabilityForeground(availability.tone)
                )
            }
            if let variant {
                ledgerFact(
                    variant,
                    symbol: discoveryText(store.model.variantInfoIconName) ?? "square.2.layers.3d",
                    color: store.palette.secondaryInk
                )
            }
            if let meta, let availability {
                ledgerFact(
                    meta,
                    symbol: discoveryText(availability.metaSystemImage) ?? "info.circle",
                    color: metaForeground(availability)
                )
            }
            if let gender {
                let label = PPUniversalCardStore.localized("Gender", fallback: "Gender")
                ledgerFact("\(label): \(gender)", symbol: "pawprint", color: store.palette.secondaryInk)
            }
            if let badge, badge != status, badge != meta, badge != variant {
                ledgerFact(badge, symbol: "info.circle", color: store.palette.secondaryInk)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: store.model.availability?.text ?? "")
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: store.model.variantInfoText ?? "")
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: store.model.badgeText ?? "")

        return Group {
            if dynamicTypeSize.isAccessibilitySize {
                facts
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        ledgerFactLine(status: status, variant: variant, meta: meta, gender: gender, badge: badge, availability: availability)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    facts
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func ledgerFactLine(
        status: String?,
        variant: String?,
        meta: String?,
        gender: String?,
        badge: String?,
        availability: PPUniversalAvailability?
    ) -> some View {
        if let status, let availability {
            ledgerFact(status, symbol: commerceAvailabilitySymbol(availability.tone),
                       color: availabilityForeground(availability.tone))
        }
        if let variant {
            ledgerFact(variant, symbol: discoveryText(store.model.variantInfoIconName) ?? "square.2.layers.3d",
                       color: store.palette.secondaryInk)
        }
        if let meta, let availability {
            ledgerFact(meta, symbol: discoveryText(availability.metaSystemImage) ?? "info.circle",
                       color: metaForeground(availability))
        }
        if let gender {
            ledgerFact("\(PPUniversalCardStore.localized("Gender", fallback: "Gender")): \(gender)",
                       symbol: "pawprint", color: store.palette.secondaryInk)
        }
        if let badge, badge != status, badge != meta, badge != variant {
            ledgerFact(badge, symbol: "info.circle", color: store.palette.secondaryInk)
        }
    }

    private func ledgerFact(_ text: String, symbol: String, color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(color)
                .accessibilityHidden(true)
            Text(text)
                .font(.custom("Beiruti-Medium", size: store.isHomePresentation ? 11.5 : 12.5, relativeTo: .footnote))
                .foregroundStyle(discoverySecondaryInk)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)
        }
        .accessibilityElement(children: .combine)
        .transition(reduceMotion ? .identity : .opacity)
    }

    private func metadataPillBackground(
        _ semanticColor: Color,
        darkOpacity: Double,
        lightOpacity: Double
    ) -> Color {
        guard store.context.isCatalogCommerce else {
            return semanticColor.opacity(
                colorScheme == .dark ? darkOpacity : lightOpacity
            )
        }

        return Color.ppSecondarySurface.opacity(
            colorScheme == .dark ? 0.72 : 0.82
        )
    }

    private func metadataPillBorder(
        _ semanticColor: Color,
        semanticOpacity: Double
    ) -> Color {
        guard store.context.isCatalogCommerce else {
            return semanticColor.opacity(semanticOpacity)
        }

        return Color.ppBorder.opacity(
            colorScheme == .dark ? 0.58 : 0.72
        )
    }

    private func genderTitle(_ gender: PPUniversalCardGender) -> String {
        switch gender {
        case .male:
            return PPUniversalCardStore.localized("Male", fallback: "Male")
        case .female:
            return PPUniversalCardStore.localized("Female", fallback: "Female")
        case .undefined:
            return PPUniversalCardStore.localized(
                "no_value",
                fallback: "Undefined"
            )
        }
    }

    private func genderForeground(
        _ gender: PPUniversalCardGender
    ) -> Color {
        switch gender {
        case .male:
            return Color(uiColor: .systemBlue)
        case .female:
            return Color(uiColor: .systemPink)
        case .undefined:
            return Color(uiColor: .secondaryLabel)
        }
    }

    @ViewBuilder
    private var favoriteControl: some View {
        if isMeasuring {
            Color.clear.frame(
                width: PPUniversalCardMetrics.minimumTouchTarget,
                height: PPUniversalCardMetrics.minimumTouchTarget
            )
        } else {
            let selected = store.isFavoriteSelected
            Button { store.tapFavorite() } label: {
                ZStack {
                    PPUniversalCardUtilitySurface(
                        selected: selected,
                        tint: primaryActionAccent
                    )
                    Image(systemName: selected ? "heart.fill" : "heart")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(selected ? primaryActionAccent : Color.ppTextPrimary)
                }
                .frame(
                    width: PPUniversalCardMetrics.utilityVisualSize,
                    height: PPUniversalCardMetrics.utilityVisualSize
                )
                .frame(
                    width: PPUniversalCardMetrics.minimumTouchTarget,
                    height: PPUniversalCardMetrics.minimumTouchTarget,
                    alignment: .topLeading
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(PPUniversalScaleButtonStyle())
            .disabled(store.favoriteBusy)
            .accessibilityLabel(PPUniversalCardStore.localized(
                selected ? "myitems_orion_remove" : "universal_favorite_add",
                fallback: selected ? "Remove from favorites" : "Add to favorites"))
        }
    }

    private var saveForLaterControl: some View {
        Button {
            if store.isSavedForLater {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            } else {
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            }
            store.tapSaveForLater()
        } label: {
            Image(systemName: saveForLaterSystemImage)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(store.isSavedForLater ? primaryActionAccent : Color.ppTextPrimary)
                .frame(width: PPUniversalCardMetrics.minimumTouchTarget, height: PPUniversalCardMetrics.minimumTouchTarget)
                .background(PPUniversalCardUtilitySurface(selected: store.isSavedForLater, tint: primaryActionAccent))
                .contentShape(Rectangle())
        }
        .buttonStyle(PPUniversalScaleButtonStyle())
        .animation(
            reduceMotion
                ? nil
                : .easeOut(duration: 0.16),
            value: store.isSavedForLater
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            PPUniversalCardStore.localized(
                "saved_for_later",
                fallback: "Save for later"
            )
        )
        .accessibilityAddTraits(.isButton)
    }

    private var saveForLaterSystemImage: String {
        store.isSavedForLater ? "bookmark.fill" : "bookmark"
    }

    private var saveForLaterIconColor: Color {
        if store.isSavedForLater {
            return primaryActionAccent
        }
        return colorScheme == .dark ? Color.white.opacity(0.92) : Color.black.opacity(0.78)
    }

    private var ownerMenu: some View {
        Menu {
            Button {
                store.tapEdit()
            } label: {
                Label(
                    PPUniversalCardStore.localized("Edit", fallback: "Edit"),
                    systemImage: "square.and.pencil"
                )
            }
            Button {
                store.tapVisibility()
            } label: {
                Label(
                    store.model.isPubliclyVisible
                        ? PPUniversalCardStore.localized(
                            "listing_hide_action",
                            fallback: "Hide"
                        )
                        : PPUniversalCardStore.localized(
                            "listing_show_action",
                            fallback: "Show"
                        ),
                    systemImage: store.model.isPubliclyVisible
                        ? "eye.slash"
                        : "eye"
                )
            }
            Button(role: .destructive) {
                store.tapDelete()
            } label: {
                Label(
                    PPUniversalCardStore.localized(
                        "Delete",
                        fallback: "Delete"
                    ),
                    systemImage: "trash"
                )
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(store.palette.ink)
                .frame(width: 44, height: 44)
                .background(.ultraThinMaterial, in: Circle())
                .overlay(
                    Circle().stroke(.white.opacity(0.20), lineWidth: 0.75)
                )
        }
        .accessibilityLabel(
            PPUniversalCardStore.localized(
                "item_options",
                fallback: "Item options"
            )
        )
    }

    // GM.AppForegroundColor is backed by the same adaptive token.
    private var cardSurface: Color { .ppForeground }

    private var primaryActionAccent: Color {
        if store.usesCarePalette {
            return store.palette.primary
        }
        return usesProductCardActionStyle || store.isHomePresentation ? HomeSemanticTone.brand : store.palette.primary
    }

    private var semanticAccent: Color {
        if store.isHomePresentation {
            switch store.context {
            case .services, .vets:
                return HomeSemanticTone.health
            case .ads, .homeAds, .adopt:
                return HomeSemanticTone.care
            case .market, .food, .accessory, .savedForLater:
                return HomeSemanticTone.brand
            }
        }

        switch store.context {
        case .services, .vets:
            return .ppCareAccent
        case .ads, .homeAds, .adopt:
            return .ppAdoptionAccent
        case .market, .food, .accessory, .savedForLater:
            return store.palette.accent
        }
    }

    @ViewBuilder
    private var cardBorder: some View {
        if store.usesCarePalette && !store.isSelected && colorSchemeContrast != .increased {
            cardShape.strokeBorder(store.palette.accent.opacity(0.14), lineWidth: 0.5)
        } else {
        switch store.borderMode {
        case .pordersDefault:
            if store.isSelected || colorSchemeContrast == .increased {
                cardShape.strokeBorder(
                    store.isSelected
                        ? store.palette.primary.opacity(0.30)
                        : store.palette.ink.opacity(
                            colorScheme == .dark ? 0.15 : 0.10
                        ),
                    lineWidth: colorSchemeContrast == .increased ? 1.5 : 0.75
                )
            } else {
                cardShape.strokeBorder(store.palette.secondaryInk.opacity(colorScheme == .dark ? 0.22 : 0.13), lineWidth: 0.75)
            }

        case .pordersDataView, .pordersForHomeView:
            if store.isSelected {
                cardShape.strokeBorder(
                    store.palette.primary.opacity(
                        colorSchemeContrast == .increased ? 0.64 : 0.36
                    ),
                    lineWidth:
                        colorSchemeContrast == .increased ? 2.5 : 2
                )
            } else {
                cardShape.strokeBorder(
                    HomeVisualTokens.cardBorder(
                        colorScheme: colorScheme,
                        contrast: colorSchemeContrast
                    ),
                    lineWidth: HomeVisualTokens.cardBorderWidth(
                        contrast: colorSchemeContrast
                    )
                )
            }
        }
    }
    }

    private var ownerID: String? {
        guard let modelObject = store.viewModel?.modelObject else { return nil }
        if let petAd = modelObject as? PetAd {
            return petAd.ownerID
        }
        if let accessory = modelObject as? PetAccessory {
            return accessory.ownerID
        }
        if let nsObject = modelObject as? NSObject {
            if nsObject.responds(to: NSSelectorFromString("ownerID")) {
                return nsObject.value(forKey: "ownerID") as? String
            }
            if nsObject.responds(to: NSSelectorFromString("serviceOwnerID")) {
                return nsObject.value(forKey: "serviceOwnerID") as? String
            }
            if nsObject.responds(to: NSSelectorFromString("userID")) {
                return nsObject.value(forKey: "userID") as? String
            }
        }
        return nil
    }

    private var ownerProfileIdentity: [String] {
        [store.model.id, String(describing: store.context), ownerID ?? ""]
    }

    private func fetchOwnerIfNeeded() {
        guard !hasFetchedOwner, let uid = ownerID, let vm = store.viewModel else { return }
        hasFetchedOwner = true
        let requestedModelID = store.model.id
        let requestedContext = store.context
        PPUniversalCellSwiftUIBridge.fetchOwnerProfile(forUID: uid, viewModel: vm) { name, avatarURL, rating in
            DispatchQueue.main.async {
                guard store.model.id == requestedModelID,
                      store.context == requestedContext,
                      ownerID == uid else { return }
                self.ownerName = name
                self.ownerAvatarURL = avatarURL
                self.ownerRating = rating
                if name == nil {
                    self.hasFetchedOwner = false
                }
            }
        }
    }

    @ViewBuilder
    private var cardIdentityEntryRow: some View {
        if showsPetAdAdvertiserEntry {
            petAdAdvertiserEntryRow
        } else if showsProductProviderEntry {
            productProviderEntryRow
        }
    }

    @ViewBuilder
    private var petAdAdvertiserEntryRow: some View {
        if isMeasuring {
            petAdAdvertiserEntryContent
        } else {
            Button(action: openPetAdAdvertiserProfile) {
                petAdAdvertiserEntryContent
            }
            .buttonStyle(.plain)
            .disabled(isOpeningProviderProfile)
            .accessibilityLabel(
                Text("\(petAdAdvertiserDisplayName), \(PPPetAdLocalization.text("pet_ad_viewer_seller_role", fallback: Language.isRTL() ? "المعلن" : "Advertiser"))")
            )
            .accessibilityHint(Text(PPPetAdLocalization.text("open_public_profile", fallback: Language.isRTL() ? "فتح الملف الشخصي العام" : "Open public profile")))
            .accessibilityIdentifier("pp.petad.advertiser.open.\(store.model.id)")
        }
    }

    private var petAdAdvertiserEntryContent: some View {
        HStack(spacing: 9) {
            petAdAdvertiserAvatar
            VStack(alignment: .leading, spacing: 1) {
                Text(petAdAdvertiserDisplayName)
                    .font(HomeFont.semiBold(13))
                    .foregroundStyle(Color.ppTextPrimary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                    .truncationMode(.tail)
                Text(PPPetAdLocalization.text("pet_ad_viewer_seller_role", fallback: Language.isRTL() ? "المعلن" : "Advertiser"))
                    .font(.custom("Beiruti-Medium", size: providerCaptionFontSize))
                    .foregroundStyle(Color.ppTextTertiary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if isOpeningProviderProfile && !isMeasuring {
                ProgressView().controlSize(.small).tint(store.palette.primary)
            } else {
                Image(systemName: store.isRightToLeft ? "chevron.left" : "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.ppTextTertiary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) {
            // Same edge-faded hairline and media-aligned inset as the Market
            // provider header; official Pure Pets ads keep the brand tint.
            PPUniversalFadedHairline(
                tint: petAdAdvertiserIsOfficialStore
                    ? store.palette.primary.opacity(colorScheme == .dark ? 0.30 : 0.22)
                    : Color.ppSeparator
            )
            .padding(.horizontal, productProviderHeaderHorizontalInset)
        }
        .contentShape(Rectangle())
        .accessibilityIdentifier("pp.petad.advertiser.profile.\(store.model.id)")
    }

    private var petAdAdvertiserIsOfficialStore: Bool {
        guard !isMeasuring else { return false }
        if let avatarString = ownerAvatarURL,
           avatarString.hasPrefix("purepets://support-logo") {
            return true
        }
        if let uid = ownerID?.trimmingCharacters(in: .whitespacesAndNewlines),
           !uid.isEmpty,
           uid == ChatThreadModel.purePetsOfficialSupportUserID() {
            return true
        }
        return false
    }

    @ViewBuilder
    private var petAdAdvertiserAvatar: some View {
        let isOfficialBrandMark = petAdAdvertiserIsOfficialStore
        ZStack {
            Group {
                if isOfficialBrandMark {
                    // Official Pure Pets ads use the bundled brand logo rather than an HTTP(S) avatar URL.
                    if let image = UIImage(named: "newlogo") {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .padding(4.5)
                    } else {
                        petAdAdvertiserAvatarPlaceholder
                    }
                } else if !isMeasuring,
                          let avatarString = ownerAvatarURL,
                          let url = URL(string: avatarString),
                          ["https", "http"].contains(url.scheme?.lowercased() ?? "") {
                    AppRemoteImage(
                        url: url,
                        cacheKey: ownerID,
                        displaySize: CGSize(width: 32, height: 32),
                        contentMode: .fill,
                        showsRetryAction: false
                    ) {
                        PPPeekabooAvatar(name: ownerName ?? "")
                    } failurePlaceholder: {
                        petAdAdvertiserAvatarPlaceholder
                    }
                } else {
                    petAdAdvertiserAvatarPlaceholder
                }
            }
            .frame(width: 32, height: 32)
            .background(isOfficialBrandMark ? Color.ppSurfaceRaised : Color.clear, in: Circle())
            .clipShape(Circle())
            .overlay {
                if isOfficialBrandMark {
                    Circle()
                        .strokeBorder(
                            colorSchemeContrast == .increased
                                ? Color.ppTextPrimary
                                : store.palette.primary.opacity(0.28),
                            lineWidth: colorSchemeContrast == .increased ? 1.0 : 0.8
                        )
                        .allowsHitTesting(false)
                }
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if isOfficialBrandMark {
                productProviderOriginSeal(isOfficial: true)
                    .offset(x: store.isRightToLeft ? -2 : 2, y: 2)
            }
        }
        .accessibilityHidden(true)
    }

    private var petAdAdvertiserAvatarPlaceholder: some View {
        ZStack {
            Circle().fill(store.palette.primary.opacity(0.10))
            Image(systemName: "person.crop.circle.fill")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(store.palette.primary)
        }
        .frame(width: 32, height: 32)
    }

    private func openPetAdAdvertiserProfile() {
        guard !isOpeningProviderProfile,
              let ad = petAdAdvertiser,
              !ad.ownerID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }

        let requestedCardID = store.model.id
        let requestedOwnerID = ad.ownerID.trimmingCharacters(in: .whitespacesAndNewlines)
        let requestedAdID = ad.adID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !requestedAdID.isEmpty else { return }

        isOpeningProviderProfile = true
        DispatchQueue.main.async {
            guard store.model.id == requestedCardID,
                  let currentAd = petAdAdvertiser,
                  currentAd.ownerID.trimmingCharacters(in: .whitespacesAndNewlines) == requestedOwnerID,
                  currentAd.adID.trimmingCharacters(in: .whitespacesAndNewlines) == requestedAdID else {
                isOpeningProviderProfile = false
                return
            }
            isOpeningProviderProfile = false
            let presenter = AppManager.sharedInstance().topViewController()
            let profile = PPPublicUserProfileHostingController(userID: requestedOwnerID, sourceAd: ad)
            if let navigationController = presenter.navigationController {
                navigationController.pushViewController(profile, animated: true)
            } else {
                let navigation = UINavigationController(rootViewController: profile)
                navigation.modalPresentationStyle = .fullScreen
                presenter.present(navigation, animated: true)
            }
        }
    }

    @ViewBuilder
    private var productProviderEntryRow: some View {
        if isMeasuring {
            productProviderEntryContent
        } else {
            Button(action: openProductProviderProfile) {
                productProviderEntryContent
            }
            .buttonStyle(PPUniversalProviderRowButtonStyle())
            .disabled(isOpeningProviderProfile)
            .accessibilityLabel(
                Text("\(productProviderDisplayName), \(PPProviderStorefrontL10n.text("open_provider_profile"))")
            )
            .accessibilityHint(Text(PPProviderStorefrontL10n.text("open_provider_profile")))
            .accessibilityIdentifier("pp.product.provider.open.\(store.model.id)")
        }
    }

    /// AXIOM OMEGA Direction F — Pure Pets Atelier Signature:
    /// Pure porcelain surface (whisper-quiet rose shimmer exclusively for the
    /// canonical official store), sculpted 30pt circular medallion with cutout
    /// provenance seal, two-tier editorial Beiruti typography, diagonal storefront
    /// portal squircle (`arrow.up.left` RTL / `arrow.up.right` LTR), and a
    /// matching edge-faded hairline aligned to the media container below.
    private var productProviderIsOfficialStore: Bool {
        guard !isMeasuring else { return false }
        if let avatarString = ownerAvatarURL,
           avatarString.hasPrefix("purepets://support-logo") {
            return true
        }
        if let uid = ownerID?.trimmingCharacters(in: .whitespacesAndNewlines),
           !uid.isEmpty,
           uid == ChatThreadModel.purePetsOfficialSupportUserID() {
            return true
        }
        return false
    }

    private var productProviderRoleSubtitle: String {
        let role = PPProviderStorefrontL10n.text("product_provider")
        guard ownerRating > 0 else { return role }
        let formattedRating = String(format: "%.1f", ownerRating)
        return "\(role) · ★ \(formattedRating)"
    }

    private var productProviderEntryContent: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 7.5) {
                productProviderAvatar

                VStack(alignment: .leading, spacing: 0.5) {
                    Text(productProviderDisplayName)
                        .font(.custom("Beiruti-Bold", size: 13, relativeTo: .subheadline))
                        .foregroundStyle(Color.ppTextPrimary)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                        .truncationMode(.tail)

                    Text(productProviderRoleSubtitle)
                        .font(.custom("Beiruti-Medium", size: 10.5, relativeTo: .caption2))
                        .foregroundStyle(colorSchemeContrast == .increased ? Color.ppTextPrimary : Color.ppTextSecondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .layoutPriority(1)

                Spacer(minLength: 4)

                productProviderDisclosureAffordance
            }
            .padding(.horizontal, productProviderHeaderHorizontalInset)
            .padding(.top, 9)
            .padding(.bottom, 7)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)

            PPUniversalFadedHairline(
                tint: productProviderIsOfficialStore
                    ? store.palette.primary.opacity(colorScheme == .dark ? 0.30 : 0.22)
                    : Color.ppSeparator
            )
            .padding(.horizontal, productProviderHeaderHorizontalInset)
        }
        .background {
            if productProviderIsOfficialStore {
                LinearGradient(
                    stops: [
                        .init(color: store.palette.primary.opacity(colorScheme == .dark ? 0.13 : 0.055), location: 0.0),
                        .init(color: Color.clear, location: 0.62)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        }
        .contentShape(Rectangle())
        .accessibilityIdentifier("pp.product.provider.profile.\(store.model.id)")
    }

    private var productProviderHeaderHorizontalInset: CGFloat {
        (store.model.prefersEdgeToEdgeMedia ? 0 : (isHomeFeedShelf ? mediaOuterInset : 4)) +
            PPUniversalCardMetrics.productProviderMediaHorizontalInset
    }

    private var productProviderDisclosureAffordance: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        let isOfficial = productProviderIsOfficialStore
        let fillColor: Color = isOfficial
            ? store.palette.primary.opacity(colorScheme == .dark ? 0.18 : 0.075)
            : Color.ppSecondarySurface.opacity(colorScheme == .dark ? 0.88 : 0.85)
        let strokeColor: Color = colorSchemeContrast == .increased
            ? Color.ppTextPrimary
            : (isOfficial
                ? store.palette.primary.opacity(colorScheme == .dark ? 0.30 : 0.18)
                : Color.ppSeparator.opacity(0.85))
        let iconColor: Color = colorSchemeContrast == .increased
            ? Color.ppTextPrimary
            : (isOfficial
                ? (colorScheme == .dark ? Color.ppAccentText : store.palette.primary)
                : Color.ppTextSecondary)
        return ZStack {
            shape.fill(fillColor)
            shape.strokeBorder(strokeColor, lineWidth: colorSchemeContrast == .increased ? 1.0 : 0.55)
            if isOpeningProviderProfile && !isMeasuring {
                ProgressView()
                    .controlSize(.mini)
                    .tint(iconColor)
            } else {
                Image(systemName: store.isRightToLeft ? "arrow.up.left" : "arrow.up.right")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(iconColor)
            }
        }
        .frame(width: 23, height: 23)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var productProviderAvatar: some View {
        let isOfficialBrandMark = productProviderIsOfficialStore
        ZStack {
            Group {
                if isOfficialBrandMark ||
                    (!isMeasuring && ownerAvatarURL?.hasPrefix("purepets://support-logo") == true) {
                    // AppRemoteImage intentionally accepts HTTP(S) URLs only. The
                    // official marketplace mark is a bundled asset, not a remote URL.
                    if let image = UIImage(named: "newlogo") {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .padding(4.5)
                    } else {
                        providerAvatarPlaceholder
                    }
                } else if !isMeasuring,
                          let avatarString = ownerAvatarURL,
                          let url = URL(string: avatarString) {
                    AppRemoteImage(
                        url: url,
                        cacheKey: ownerID,
                        displaySize: CGSize(width: 30, height: 30),
                        contentMode: .fill,
                        showsRetryAction: false
                    ) {
                        PPPeekabooAvatar(name: ownerName ?? "")
                    } failurePlaceholder: {
                        providerAvatarPlaceholder
                    }
                } else {
                    providerAvatarPlaceholder
                }
            }
            .frame(width: 30, height: 30)
            .background(Color.ppSurfaceRaised, in: Circle())
            .clipShape(Circle())
            .overlay {
                Circle()
                    .strokeBorder(
                        colorSchemeContrast == .increased
                            ? Color.ppTextPrimary
                            : (isOfficialBrandMark ? store.palette.primary.opacity(0.28) : Color.ppSeparator),
                        lineWidth: colorSchemeContrast == .increased ? 1.0 : 0.8
                    )
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            productProviderOriginSeal(isOfficial: isOfficialBrandMark)
                .offset(x: store.isRightToLeft ? -2 : 2, y: 2)
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func productProviderOriginSeal(isOfficial: Bool) -> some View {
        if isOfficial {
            ZStack {
                Circle()
                    .fill(Color.ppForeground)
                if let verifiedImage = UIImage(named: "verify_icon_colored") {
                    Image(uiImage: verifiedImage.withRenderingMode(.alwaysOriginal))
                        .renderingMode(.original)
                        .resizable()
                        .scaledToFit()
                        .padding(1.25)
                } else {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(store.palette.primary)
                }
            }
            .frame(width: 15, height: 15)
            .allowsHitTesting(false)
        } else {
            ZStack {
                Circle()
                    .fill(Color.ppSecondarySurface)
                Image(systemName: "storefront.fill")
                    .font(.system(size: 6, weight: .bold))
                    .foregroundStyle(Color.ppTextSecondary)
            }
            .frame(width: 13, height: 13)
            .overlay {
                Circle()
                    .strokeBorder(Color.ppForeground, lineWidth: 1.5)
            }
            .allowsHitTesting(false)
        }
    }

    private var providerAvatarPlaceholder: some View {
        ZStack {
            Color.ppPrimary.opacity(0.10)
            Image(systemName: "storefront.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(store.palette.primary)
        }
        .frame(width: 30, height: 30)
    }

    private func openProductProviderProfile() {
        guard !isOpeningProviderProfile,
              let accessory = productProviderAccessory else { return }

        isOpeningProviderProfile = true
        let requestedCardID = store.model.id
        let requestedOwnerID = accessory.ownerID

        PPAccessoryViewerLegacyBridge.fetchOwner(for: accessory) { owner, _ in
            DispatchQueue.main.async {
                guard showProductProviders,
                      userShowProductProviders,
                      store.model.id == requestedCardID,
                      productProviderAccessory?.ownerID == requestedOwnerID else {
                    isOpeningProviderProfile = false
                    return
                }
                isOpeningProviderProfile = false

                guard let owner else {
                    let presenter = AppManager.sharedInstance().topViewController()
                    PPAlertHelper.showInfo(
                        in: presenter,
                        title: PPProviderStorefrontL10n.text("provider_profile_unavailable_title"),
                        subtitle: PPProviderStorefrontL10n.text("provider_profile_unavailable")
                    )
                    return
                }

                let presenter = AppManager.sharedInstance().topViewController()
                let categoryIdentifier = accessory.isPetMedicine ? "pharmacy" : "marketplace"
                let profile = PPProviderStorefrontProductsViewController(
                    seller: owner,
                    items: [accessory] as NSArray,
                    categoryIdentifier: categoryIdentifier
                )
                profile.parentVC = presenter

                if let navigationController = presenter.navigationController {
                    navigationController.pushViewController(profile, animated: true)
                } else {
                    presenter.present(profile, animated: true)
                }
            }
        }
    }

    @ViewBuilder
    private var ownerDetailsRow: some View {
        if let name = ownerName {
            HStack(spacing: 8) {
                if let avatarString = ownerAvatarURL,
                   avatarString.hasPrefix("purepets://support-logo") {
                    Group {
                        if let image = UIImage(named: "newlogo") {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFit()
                                .padding(3.5)
                        } else {
                            ownerAvatarPlaceholder
                        }
                    }
                    .frame(width: 24, height: 24)
                    .background(Color.ppSurfaceRaised, in: Circle())
                    .clipShape(Circle())
                } else if let avatarString = ownerAvatarURL,
                          let url = URL(string: avatarString) {
                    AppRemoteImage(
                        url: url,
                        cacheKey: ownerID,
                        displaySize: CGSize(width: 24, height: 24),
                        contentMode: .fill,
                        showsRetryAction: false
                    ) {
                        PPPeekabooAvatar(name: name)
                    } failurePlaceholder: {
                        ownerAvatarPlaceholder
                    }
                    .frame(width: 24, height: 24)
                    .clipShape(Circle())
                } else {
                    Image(systemName: "person.crop.circle.fill")
                        .resizable()
                        .frame(width: 24, height: 24)
                        .foregroundStyle(.gray.opacity(0.3))
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .font(HomeFont.semiBold(13))
                        .foregroundStyle(Color(uiColor: .label))
                        .lineLimit(1)

                    if ownerRating > 0.0 {
                        HStack(spacing: 2) {
                            Image(systemName: "star.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(Color.yellow)
                            Text(String(format: "%.1f", ownerRating))
                                .font(.custom("Beiruti-Medium", size: 12))
                                .foregroundStyle(Color(uiColor: .secondaryLabel))
                        }
                    }
                }

                Spacer(minLength: 0)

                Button {
                    PPUniversalHaptics.light()
                    store.delegate?.ppUniversalCell_tapChat?(store.viewModel!)
                } label: {
                    Image(systemName: "message.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(store.palette.primary)
                        .frame(width: 24, height: 24)
                        .background(store.palette.primary.opacity(0.12), in: Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.vertical, 4)
        }
    }

    private var ownerAvatarPlaceholder: some View {
        Image(systemName: "person.crop.circle.fill")
            .resizable()
            .foregroundStyle(.gray.opacity(0.3))
    }

    private func verticalMediaHeight(for size: CGSize) -> CGFloat {
        if store.layout == .vertical {
            return max(112, size.width - 8)
        }

        let maximumFraction: CGFloat
        let preferredRatio: CGFloat

        if store.context.isAdvertisement {
            maximumFraction = 0.44
            preferredRatio = min(
                max(store.model.preferredAspectRatio, 0.78),
                0.92
            )
        } else if store.context == .adopt {
            maximumFraction = 0.46
            preferredRatio = 0.88
        } else if store.context.isServiceLike {
            maximumFraction = 0.43
            preferredRatio = 0.72
        } else {
            maximumFraction = 0.43
            preferredRatio = min(
                max(store.model.preferredAspectRatio, 0.70),
                0.82
            )
        }

        let preferred = max(112, (size.width - 8) * preferredRatio)
        let maximum = max(112, size.height * maximumFraction)
        return min(preferred, maximum)
    }

    private var homeMediaHeight: CGFloat {
        isAdsMode
            ? HomeUniversalCardSizing.advertisementMediaHeight
            : HomeUniversalCardSizing.productMediaHeight
    }

    private var mediaContentInset: CGFloat {
        // Product and advertisement photography occupy the complete media container with zero inset.
        if isProductImagePresentation || isAdsMode {
            return 0
        }
        if store.isHomePresentation {
            return 6
        }
        // No inset for market cards – they should fill the container edge‑to‑edge.
        if store.context == .market {
            return 0
        }
        guard store.model.prefersContainedImage,
              !shouldFillMediaImage else {
            return 0
        }
        return 9
    }

    private var shouldFillMediaImage: Bool {
        if isFoodPresentation || isProductCommercePresentation || isAdsMode {
            return true
        }
        if store.model.prefersContainedImage {
            return false
        }
        return true
    }

    private var hasPrice: Bool {
        store.context != .adopt &&
            (store.model.price != nil ||
             store.model.priceText?.isEmpty == false)
    }

    private var displayPrice: String {
        if let price = store.model.price {
            return formattedPrice(price)
        }
        if let priceText = store.model.priceText,
           !priceText.isEmpty {
            return priceText
        }
        return ""
    }

    private func formattedPrice(_ value: Decimal) -> String {
        let number = formattedNumber(value)
        if store.isHomePresentation {
            return store.isRightToLeft
                ? "\(HomeModelAdapter.isolated(number)) \(normalizedCurrency)"
                : "\(normalizedCurrency) \(HomeModelAdapter.isolated(number))"
        }
        return store.isRightToLeft
            ? "\(number) \(normalizedCurrency)"
            : "\(normalizedCurrency) \(number)"
    }

    private func formattedNumber(_ value: Decimal) -> String {
        PPUniversalPriceNumber.format(value, arabic: store.isHomePresentation && store.isRightToLeft)
    }

    private var normalizedCurrency: String {
        let raw = store.model.currencyCode.uppercased()
        if raw.contains("QAR") || raw.contains("RIAL") || raw.contains("ر.ق") || raw.contains("ريال") {
            return PPUniversalCardStore.localized("Rials", fallback: "QAR")
        }
        if raw.contains("EGP") || raw.contains("POUND") || raw.contains("ج.م") || raw.contains("جنيه") {
            return PPUniversalCardStore.localized("EGP", fallback: "EGP")
        }
        if raw.contains("SAR") || raw.contains("ر.س") {
            return PPUniversalCardStore.localized("SAR", fallback: "SAR")
        }
        if raw.contains("AED") || raw.contains("د.إ") {
            return PPUniversalCardStore.localized("AED", fallback: "AED")
        }
        return raw.isEmpty ? PPUniversalCardStore.localized("Rials", fallback: "QAR") : PPUniversalCardStore.localized(raw, fallback: raw)
    }

    private var primaryActionTitle: String {
        if store.context == .savedForLater {
            if store.isSavedForLaterMoveInFlight {
                switch store.savedForLaterPendingOperation {
                case "notify": return PPUniversalCardStore.localized("notify_me_loading", fallback: "Saving alert")
                case "check": return PPUniversalCardStore.localized("saved_stock_checking", fallback: "Checking…")
                default: return PPUniversalCardStore.localized("moving_to_cart", fallback: "Moving to cart…")
                }
            }
            if (store.model.availability?.tone ?? .neutral) == .neutral {
                return PPUniversalCardStore.localized("saved_stock_check_action", fallback: "Check stock")
            }
            if store.model.availability?.tone == .unavailable {
                return PPUniversalCardStore.localized(
                    "home_pulse_notify_available",
                    fallback: "Notify me"
                )
            }
            return PPUniversalCardStore.localized(
                "move_to_cart",
                fallback: "Move to cart"
            )
        }
        guard store.model.usesQuantityControl else {
            return PPUniversalCardStore.localized(
                "Details",
                fallback: "Details"
            )
        }
        if store.requiresVariantSelection {
            // A family card opens the variant chooser; it does not add
            // an unconfigured item. The CTA must describe the real action.
            return store.quantity > 0
                ? PPUniversalCardStore.localized("universal_variant_review_options", fallback: "Review options")
                : PPUniversalCardStore.localized("universal_variant_choose_options", fallback: "Choose options")
        }
        if store.isOutOfStock {
            if store.isNotifyInFlight {
                return PPUniversalCardStore.localized(
                    "notify_me_loading",
                    fallback: "Saving alert"
                )
            }
            if store.notifySucceeded {
                return PPAccessoryViewerL10n.text("universal_cart_alert_saved")
            }
            return PPUniversalCardStore.localized(
                "notify_me",
                fallback: "Notify me"
            )
        }
        if store.quantity > 0 {
            return "\(PPUniversalCardStore.localized("InCart", fallback: "In cart")) • \(store.quantity)"
        }
        return PPUniversalCardStore.localized(
            "addToCart",
            fallback: "Add to cart"
        )
    }

    private var primaryActionIcon: String {
        if store.context == .savedForLater {
            if store.isSavedForLaterMoveInFlight { return "hourglass" }
            switch store.model.availability?.tone ?? .neutral {
            case .unavailable: return "bell.badge.fill"
            case .neutral: return "arrow.clockwise"
            default: return "cart.badge.plus"
            }
        }
        guard store.model.usesQuantityControl else {
            if isAdAction {
                return "megaphone.fill"
            }
            if store.model.prefersNavigationChevron {
                return "chevron.forward"
            }
            return store.isRightToLeft ? "arrow.up.left" : "arrow.up.right"
        }
        if store.requiresVariantSelection {
            return "slider.horizontal.3"
        }
        if store.isOutOfStock {
            return store.notifySucceeded
                ? "checkmark.circle.fill"
                : "bell.badge.fill"
        }
        return store.quantity > 0 ? "cart.fill" : "cart"
    }

    private var primaryActionForeground: Color {
        if isAdAction {
            return .white
        }
        if store.model.usesQuantityControl &&
            store.quantity > 0 &&
            !store.isOutOfStock {
            return primaryActionAccent
        }
        return store.isOutOfStock ? .white : store.palette.onPrimary
    }

    @ViewBuilder
    private var primaryActionBackground: some View {
        if store.isOutOfStock {
            Color(uiColor: .secondaryLabel)
        } else if usesAdsModeCTAGradient {
            adsModeCTAGradient
        } else if store.model.usesQuantityControl && store.quantity > 0 {
            primaryActionAccent.opacity(
                colorScheme == .dark ? 0.18 : 0.09
            )
        } else {
            primaryActionAccent
        }
    }

    private var primaryActionBorder: Color {
        if isAdAction {
            return .clear
        }
        if store.model.usesQuantityControl && store.quantity > 0 {
            return primaryActionAccent.opacity(0.20)
        }
        return .clear
    }

    private var isAdsMode: Bool {
        store.context.isAdvertisement || store.isSuggestionsAd
    }

    private var isAdAction: Bool {
        isAdsMode && !store.model.usesQuantityControl
    }

    private var usesAdsModeCTAGradient: Bool {
        (store.context.isAdvertisement || store.isSuggestionsAd) && !store.model.usesQuantityControl
    }

    private var adsModeCTAGradient: LinearGradient {
        LinearGradient(
            gradient: Gradient(colors: [
                primaryActionAccent,
                primaryActionAccent
            ]),
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private func availabilityForeground(
        _ tone: PPUniversalAvailability.Tone
    ) -> Color {
        switch tone {
        case .available:
            return store.palette.success
        case .limited:
            return store.palette.warning
        case .unavailable:
            return store.palette.destructive
        case .used:
            return semanticAccent
        case .neutral:
            return store.palette.secondaryInk
        }
    }

    private func metaForeground(
        _ availability: PPUniversalAvailability
    ) -> Color {
        if store.context.isAdvertisement || store.isSuggestionsAd {
            return store.palette.primary
        }
        if availability.metaSystemImage == "star.fill" {
            return Color(uiColor: .systemYellow)
        } else if availability.metaSystemImage == "mappin.slash" {
            return Color(uiColor: .secondaryLabel)
        } else {
            return semanticAccent
        }
    }

    private var usesCompressedAccessibilityLayout: Bool {
        false
    }

    private var universalCardActionHeight: CGFloat {
        if isHomeFeedShelf {
            return PPProductCardActionMetrics.height(for: dynamicTypeSize)
        }
        if store.isHomePresentation {
            return dynamicTypeSize.isAccessibilitySize ? 50 : 38
        }
        return usesProductCardActionStyle
            ? PPProductCardActionMetrics.height(for: dynamicTypeSize)
            : (dynamicTypeSize.isAccessibilitySize ? 52 : 44)
    }

    private var standardActionHeight: CGFloat {
        guard usesProductCardActionStyle || store.isHomePresentation else {
            return dynamicTypeSize.isAccessibilitySize ? 52 : (isCareMedicine ? 44 : HomeVisualTokens.minimumTouchTarget - 4)
        }
        return universalCardActionHeight
    }

    /// On Home presentation, all cart and action states maintain uniform geometry.
    private var homeCartActionHeight: CGFloat {
        guard usesProductCardActionStyle || store.isHomePresentation else {
            return standardActionHeight
        }
        return universalCardActionHeight
    }

    /// Ads and standard actions maintain uniform action geometry on Home presentation.
    private var standardActionVisualHeight: CGFloat {
        guard usesProductCardActionStyle || store.isHomePresentation else {
            return standardActionHeight
        }
        return universalCardActionHeight
    }

    private var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: cardRadius, style: .continuous)
    }

    private var imageShape: PPUniversalMediaRoundedShape {
        PPUniversalMediaRoundedShape(
            topRadius: mediaTopRadius,
            bottomRadius: mediaBottomRadius
        )
    }

    private var actionShape: RoundedRectangle {
        RoundedRectangle(
            cornerRadius: PPUniversalCardMetrics.actionCornerRadius,
            style: .continuous
        )
    }
}

// MARK: - UIKit-backed Media and Favorite Controls

// MARK: - Product media canvas
// The photograph stays aspect-fit. Only the unused canvas is extended from its
// nearest image edge. This never crops a product, embedded text or dimensions.
enum PPUniversalProductMediaGeometry {
    static func fittedRect(image: CGSize, canvas: CGRect) -> CGRect {
        guard image.width.isFinite, image.height.isFinite,
              canvas.width.isFinite, canvas.height.isFinite,
              image.width > 0, image.height > 0,
              canvas.width > 0, canvas.height > 0 else { return .zero }
        let scale = min(canvas.width / image.width, canvas.height / image.height)
        let size = CGSize(width: image.width * scale, height: image.height * scale)
        return CGRect(x: canvas.midX - size.width / 2,
                      y: canvas.midY - size.height / 2,
                      width: size.width, height: size.height)
    }

    static func gaps(image: CGSize, canvas: CGRect) -> (first: CGRect, second: CGRect, horizontal: Bool)? {
        let fit = fittedRect(image: image, canvas: canvas)
        guard !fit.isEmpty else { return nil }
        if canvas.width - fit.width > 0.01 {
            return (CGRect(x: canvas.minX, y: canvas.minY, width: max(0, fit.minX - canvas.minX), height: canvas.height),
                    CGRect(x: fit.maxX, y: canvas.minY, width: max(0, canvas.maxX - fit.maxX), height: canvas.height), true)
        }
        if canvas.height - fit.height > 0.01 {
            return (CGRect(x: canvas.minX, y: canvas.minY, width: canvas.width, height: max(0, fit.minY - canvas.minY)),
                    CGRect(x: canvas.minX, y: fit.maxY, width: canvas.width, height: max(0, canvas.maxY - fit.maxY)), false)
        }
        return nil
    }
}

/// Shared by the UIKit-hosted Universal Cell and the older SwiftUI fallbacks.
/// Two reusable edge layers sample the existing decoded bitmap: no additional
/// network request, full-size image generation, or per-scroll animation.
class PPUniversalAdaptiveProductImageView: UIImageView {
    var adaptiveProductMedia = false {
        didSet {
            if oldValue != adaptiveProductMedia {
                invalidateIntrinsicContentSize()
                invalidateEdgeCanvas()
            }
        }
    }
    var adaptivePlaceholder: UIImage? {
        didSet { if oldValue !== adaptivePlaceholder { invalidateEdgeCanvas() } }
    }
    private let firstEdge = CALayer()
    private let secondEdge = CALayer()
    private var hasEdgeLayers = false
    private var lastBounds = CGRect.null
    private var edgeSource: CGImage?
    private var edgeSourceImage: UIImage?

    override var intrinsicContentSize: CGSize {
        adaptiveProductMedia
            ? CGSize(width: UIView.noIntrinsicMetric, height: UIView.noIntrinsicMetric)
            : super.intrinsicContentSize
    }

    override var image: UIImage? {
        didSet {
            if oldValue !== image { invalidateEdgeCanvas() }
        }
    }

    private func invalidateEdgeCanvas() {
        lastBounds = .null
        edgeSource = nil
        edgeSourceImage = nil
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        firstEdge.contents = nil
        secondEdge.contents = nil
        firstEdge.isHidden = true
        secondEdge.isHidden = true
        backgroundColor = .clear
        CATransaction.commit()
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard lastBounds != bounds else { return }
        lastBounds = bounds
        guard adaptiveProductMedia, let image,
              image !== adaptivePlaceholder, !image.isSymbolImage,
              image.size.width > 0, image.size.height > 0,
              bounds.width > 0, bounds.height > 0 else { return }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        if !hasEdgeLayers {
            for edge in [firstEdge, secondEdge] {
                edge.contentsGravity = .resize
                edge.magnificationFilter = .linear
                edge.minificationFilter = .linear
                edge.isHidden = true
                layer.addSublayer(edge)
            }
            hasEdgeLayers = true
        }

        // Normal remote thumbnails are already upright. Normalize only unusual
        // orientations/CI-backed images into a tiny edge-sampling bitmap.
        if edgeSourceImage !== image {
            edgeSourceImage = image
            if image.imageOrientation == .up, let cg = image.cgImage {
                edgeSource = cg
            } else {
                let scale = 64 / max(image.size.width, image.size.height)
                let sampleSize = CGSize(width: max(1, image.size.width * scale),
                                        height: max(1, image.size.height * scale))
                let format = UIGraphicsImageRendererFormat()
                format.scale = 1
                format.opaque = false
                edgeSource = UIGraphicsImageRenderer(size: sampleSize, format: format).image { _ in
                    image.draw(in: CGRect(origin: .zero, size: sampleSize))
                }.cgImage
            }
        }
        guard let source = edgeSource else { return }
        // Transparent catalog artwork needs a stable photographic canvas in
        // both themes rather than exposing the dark card through alpha.
        switch source.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast:
            backgroundColor = .clear
        default:
            backgroundColor = UIColor(white: 0.97, alpha: 1)
        }

        guard let gaps = PPUniversalProductMediaGeometry.gaps(image: image.size, canvas: bounds) else {
            firstEdge.isHidden = true
            secondEdge.isHidden = true
            return
        }
        let pixelX = 1 / CGFloat(max(1, source.width))
        let pixelY = 1 / CGFloat(max(1, source.height))
        let firstSample = gaps.horizontal
            ? CGRect(x: 0, y: 0, width: pixelX, height: 1)
            : CGRect(x: 0, y: 0, width: 1, height: pixelY)
        let secondSample = gaps.horizontal
            ? CGRect(x: 1 - pixelX, y: 0, width: pixelX, height: 1)
            : CGRect(x: 0, y: 1 - pixelY, width: 1, height: pixelY)

        for (edge, frame, sample) in [(firstEdge, gaps.first, firstSample), (secondEdge, gaps.second, secondSample)] {
            edge.frame = frame
            edge.contents = source
            edge.contentsRect = sample
            edge.isHidden = frame.isEmpty
        }
    }
}

@available(iOS 16.0, *)
private final class PPUniversalMirroredImageView: PPUniversalAdaptiveProductImageView {
    weak var mirroredBackgroundImageView: UIImageView?
    var mirrorsWithoutTransition = false
    var usesAspectFitContainment = false {
        didSet {
            if usesAspectFitContainment {
                super.contentMode = .scaleAspectFit
                layer.contentsGravity = CALayerContentsGravity.resizeAspect
            }
        }
    }

    override var contentMode: UIView.ContentMode {
        get {
            usesAspectFitContainment ? .scaleAspectFit : super.contentMode
        }
        set {
            super.contentMode = usesAspectFitContainment ? .scaleAspectFit : newValue
        }
    }
    private var petFaceFocusEnabled = false
    private var petFaceFocusSignature: String?
    private var petFaceFocusPlaceholder: UIImage?
    private var petFaceFocusImage: UIImage?
    private var petFaceFocusPoint: CGPoint?

    override var image: UIImage? {
        didSet {
            if let mirroredBackgroundImageView, !mirroredBackgroundImageView.isHidden,
               mirroredBackgroundImageView.image !== image {
                if mirrorsWithoutTransition {
                    mirroredBackgroundImageView.image = image
                } else {
                    let duration: TimeInterval = image == nil ? 0.0 : 0.25
                    UIView.transition(
                        with: mirroredBackgroundImageView,
                        duration: duration,
                        options: .transitionCrossDissolve,
                        animations: {
                            mirroredBackgroundImageView.image = self.image
                        },
                        completion: nil
                    )
                }
            }
            requestPetFaceFocus(for: image)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if usesAspectFitContainment {
            layer.contentsGravity = .resizeAspect
            layer.contentsRect = CGRect(x: 0, y: 0, width: 1, height: 1)
        } else {
            applyPetFaceFocusIfPossible()
        }
    }

    func configurePetFaceFocus(
        enabled: Bool,
        signature: String,
        placeholder: UIImage?
    ) {
        let signatureChanged = petFaceFocusSignature != signature
        let configurationChanged =
            petFaceFocusEnabled != enabled ||
            signatureChanged

        petFaceFocusEnabled = enabled
        petFaceFocusSignature = signature
        petFaceFocusPlaceholder = placeholder

        guard configurationChanged else { return }
        petFaceFocusImage = nil
        petFaceFocusPoint = nil
        resetPetFaceFocusCrop()
        if !signatureChanged {
            requestPetFaceFocus(for: image)
        }
    }

    private func requestPetFaceFocus(for image: UIImage?) {
        guard petFaceFocusEnabled,
              let image
        else {
            resetPetFaceFocusCrop()
            return
        }

        if let placeholder = petFaceFocusPlaceholder,
           image === placeholder {
            resetPetFaceFocusCrop()
            return
        }

        if let focusedImage = petFaceFocusImage,
           focusedImage === image,
           petFaceFocusPoint != nil {
            applyPetFaceFocusIfPossible()
            return
        }

        petFaceFocusImage = image
        petFaceFocusPoint = nil
        resetPetFaceFocusCrop()
        let signature = petFaceFocusSignature

        // Reuse the pet-ad gallery's Vision detector and cache for the same framing logic.
        PPPetFaceFocusDetector.shared.detectFocusPoint(for: image) { [weak self] focusPoint in
            guard Thread.isMainThread else {
                DispatchQueue.main.async { [weak self] in
                    guard let self,
                          self.petFaceFocusEnabled,
                          self.petFaceFocusSignature == signature,
                          let displayedImage = self.image,
                          displayedImage === image
                    else {
                        return
                    }
                    self.petFaceFocusImage = image
                    self.petFaceFocusPoint = focusPoint
                    self.applyPetFaceFocusIfPossible()
                }
                return
            }
            guard let self,
                  self.petFaceFocusEnabled,
                  self.petFaceFocusSignature == signature,
                  let displayedImage = self.image,
                  displayedImage === image
            else {
                return
            }
            self.petFaceFocusImage = image
            self.petFaceFocusPoint = focusPoint
            self.applyPetFaceFocusIfPossible()
        }
    }

    private func applyPetFaceFocusIfPossible() {
        guard petFaceFocusEnabled,
              let image = petFaceFocusImage,
              let displayedImage = self.image,
              displayedImage === image,
              let focusPoint = petFaceFocusPoint,
              image.size.width > 0,
              image.size.height > 0,
              bounds.width > 0,
              bounds.height > 0
        else {
            return
        }

        let imageAspect = image.size.width / image.size.height
        let viewAspect = bounds.width / bounds.height
        var cropWidth: CGFloat = 1
        var cropHeight: CGFloat = 1

        if imageAspect > viewAspect {
            cropWidth = viewAspect / imageAspect
        } else {
            cropHeight = imageAspect / viewAspect
        }

        let centerX = min(max(focusPoint.x, 0), 1)
        let centerY = min(max(focusPoint.y, 0), 1)
        let originX = min(max(centerX - (cropWidth * 0.5), 0), 1 - cropWidth)
        let originY = min(max(centerY - (cropHeight * 0.5), 0), 1 - cropHeight)
        let contentsRect = CGRect(
            x: originX,
            y: originY,
            width: cropWidth,
            height: cropHeight
        )

        layer.contentsGravity = CALayerContentsGravity.resizeAspectFill
        layer.contentsRect = contentsRect
        mirroredBackgroundImageView?.layer.contentsGravity = CALayerContentsGravity.resizeAspectFill
        mirroredBackgroundImageView?.layer.contentsRect = contentsRect
    }

    private func resetPetFaceFocusCrop() {
        let fullImageRect = CGRect(x: 0, y: 0, width: 1, height: 1)
        layer.contentsGravity = usesAspectFitContainment
            ? CALayerContentsGravity.resizeAspect
            : CALayerContentsGravity.resizeAspectFill
        layer.contentsRect = fullImageRect
        mirroredBackgroundImageView?.layer.contentsGravity = CALayerContentsGravity.resizeAspectFill
        mirroredBackgroundImageView?.layer.contentsRect = fullImageRect
    }
}

@available(iOS 16.0, *)
private final class PPUniversalMediaContainerView: PPUniversalGradientView {
    var topCornerRadius: CGFloat = 20 {
        didSet { if oldValue != topCornerRadius { setNeedsLayout() } }
    }

    var bottomCornerRadius: CGFloat = 8 {
        didSet { if oldValue != bottomCornerRadius { setNeedsLayout() } }
    }

    // Home's explicit canvas is the single geometry authority. Non-Home
    // callers keep their existing Auto Layout and individual mask behavior.
    var usesExactHomeBounds = false

    weak var primaryImageView: UIView?
    weak var backgroundImageView: UIView?
    weak var washView: UIView?
    private var lastMaskGeometry: MaskGeometry?

    private struct MaskGeometry: Equatable {
        let container: CGRect
        let primary: CGRect?
        let background: CGRect?
        let wash: CGRect?
        let top: CGFloat
        let bottom: CGFloat
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if usesExactHomeBounds {
            layoutHomeMediaCanvas()
            return
        }
        let geometry = MaskGeometry(container: bounds, primary: primaryImageView?.bounds,
                                    background: backgroundImageView?.bounds, wash: washView?.bounds,
                                    top: topCornerRadius, bottom: bottomCornerRadius)
        guard lastMaskGeometry != geometry else { return }
        lastMaskGeometry = geometry
        ppUniversalApplyMediaCornerMask(
            to: self,
            topRadius: topCornerRadius,
            bottomRadius: bottomCornerRadius
        )
        if let backgroundImageView {
            ppUniversalApplyMediaCornerMask(
                to: backgroundImageView,
                topRadius: topCornerRadius,
                bottomRadius: bottomCornerRadius
            )
        }
        if let washView {
            ppUniversalApplyMediaCornerMask(
                to: washView,
                topRadius: topCornerRadius,
                bottomRadius: bottomCornerRadius
            )
        }
        if let primaryImageView {
            ppUniversalApplyMediaCornerMask(
                to: primaryImageView,
                topRadius: topCornerRadius,
                bottomRadius: bottomCornerRadius
            )
        }
    }

    private func layoutHomeMediaCanvas() {
        guard bounds.width > 0, bounds.height > 0 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        let childBounds = CGRect(origin: .zero, size: bounds.size)
        let childCenter = CGPoint(x: bounds.midX, y: bounds.midY)
        for child in [backgroundImageView, washView, primaryImageView].compactMap({ $0 }) {
            // Set bounds and center, not frame, to preserve the background's
            // existing scale transform. The parent mask clips the entire canvas.
            let changed = child.bounds != childBounds || child.center != childCenter
            if changed {
                child.bounds = childBounds
                child.center = childCenter
            }
            if child.layer.mask != nil { child.layer.mask = nil }
            if changed {
                child.setNeedsLayout()
                child.layoutIfNeeded()
            }
        }

        let geometry = MaskGeometry(container: bounds, primary: nil,
                                    background: nil, wash: nil,
                                    top: topCornerRadius, bottom: bottomCornerRadius)
        guard lastMaskGeometry != geometry else { return }
        lastMaskGeometry = geometry
        ppUniversalApplyMediaCornerMask(to: self, topRadius: topCornerRadius,
                                         bottomRadius: bottomCornerRadius)
    }
}

private func ppUniversalApplyMediaCornerMask(
    to view: UIView,
    topRadius: CGFloat,
    bottomRadius: CGFloat
) {
    view.clipsToBounds = true
    guard !view.bounds.isEmpty else {
        return
    }

    let maskLayer: CAShapeLayer
    if let existing = view.layer.mask as? CAShapeLayer {
        maskLayer = existing
    } else {
        maskLayer = CAShapeLayer()
        maskLayer.contentsScale = UIScreen.main.scale
        view.layer.mask = maskLayer
    }

    maskLayer.frame = view.bounds
    maskLayer.path = ppUniversalMediaCornerPath(
        in: view.bounds,
        topRadius: topRadius,
        bottomRadius: bottomRadius
    )
}

private func ppUniversalMediaCornerPath(
    in rect: CGRect,
    topRadius: CGFloat,
    bottomRadius: CGFloat
) -> CGPath {
    guard rect.width > 0, rect.height > 0 else {
        return UIBezierPath(rect: rect).cgPath
    }

    let maximumRadius = min(rect.width, rect.height) * 0.5
    let top = min(max(0, topRadius), maximumRadius)
    let bottom = min(max(0, bottomRadius), maximumRadius)
    let path = CGMutablePath()

    path.move(to: CGPoint(x: rect.minX + top, y: rect.minY))
    path.addArc(
        tangent1End: CGPoint(x: rect.maxX, y: rect.minY),
        tangent2End: CGPoint(x: rect.maxX, y: rect.maxY),
        radius: top
    )
    path.addArc(
        tangent1End: CGPoint(x: rect.maxX, y: rect.maxY),
        tangent2End: CGPoint(x: rect.minX, y: rect.maxY),
        radius: bottom
    )
    path.addArc(
        tangent1End: CGPoint(x: rect.minX, y: rect.maxY),
        tangent2End: CGPoint(x: rect.minX, y: rect.minY),
        radius: bottom
    )
    path.addArc(
        tangent1End: CGPoint(x: rect.minX, y: rect.minY),
        tangent2End: CGPoint(x: rect.maxX, y: rect.minY),
        radius: top
    )
    path.closeSubpath()
    return path
}

private struct PPMarketplaceThumbnailSizeKey: EnvironmentKey {
    static let defaultValue: CGSize? = nil
}

extension EnvironmentValues {
    var marketplaceThumbnailSize: CGSize? {
        get { self[PPMarketplaceThumbnailSizeKey.self] }
        set { self[PPMarketplaceThumbnailSizeKey.self] = newValue }
    }
}

@available(iOS 16.0, *)
private struct PPUniversalImageRepresentable: UIViewRepresentable {
    // Rebind the existing UIKit view on sign-in/out even when the URL is unchanged.
    @ObservedObject private var imageAccount = AppFeedImageScopeObserver.shared
    let references: PPUniversalUIKitReferences
    let signature: String
    // Service artwork's presentation signature includes geometry and theme.
    // Its Home image request instead follows the underlying image identity.
    var homeServiceImageIdentity: String? = nil
    let imageURL: String?
    let cacheKey: String?
    let placeholder: UIImage?
    let placeholderSystemImage: String
    let topCornerRadius: CGFloat
    let bottomCornerRadius: CGFloat
    let usesAspectFitContainment: Bool
    let contained: Bool
    let fillsEmptyAreaWithImageBackground: Bool
    let focusesPetFace: Bool
    var adaptiveProductMedia = false
    let imageLoader: PPImageLoader?
    @Environment(\.isHomeFeedShelf) private var isHomeFeedShelf
    @Environment(\.homeVerticalScrollActive) private var homeVerticalScrollActive
    @Environment(\.homeShelfCardOrdinal) private var homeShelfCardOrdinal
    @Environment(\.marketplaceThumbnailSize) private var marketplaceThumbnailSize
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize,
        uiView: PPUniversalGradientView,
        context: Context
    ) -> CGSize? {
        guard let width = proposal.width, let height = proposal.height,
              width.isFinite, height.isFinite, width > 0, height > 0 else {
            return nil
        }
        return CGSize(width: width, height: height)
    }

    func makeUIView(context: Context) -> PPUniversalGradientView {
        let container = PPUniversalMediaContainerView()
        container.usesExactHomeBounds = isHomeFeedShelf
        container.topCornerRadius = topCornerRadius
        container.bottomCornerRadius = bottomCornerRadius
        container.translatesAutoresizingMaskIntoConstraints = true
        container.backgroundColor = .clear
        container.clipsToBounds = true
        container.isAccessibilityElement = false

        let backgroundImageView = UIImageView()
        backgroundImageView.translatesAutoresizingMaskIntoConstraints = isHomeFeedShelf
        backgroundImageView.clipsToBounds = true
        backgroundImageView.contentMode = .scaleAspectFill
        backgroundImageView.alpha = 0
        backgroundImageView.isHidden = true
        backgroundImageView.transform = CGAffineTransform(scaleX: 1.08, y: 1.08)
        container.addSubview(backgroundImageView)

        let washView = UIView()
        washView.translatesAutoresizingMaskIntoConstraints = isHomeFeedShelf
        washView.isUserInteractionEnabled = false
        washView.backgroundColor = UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor.black.withAlphaComponent(0.18)
                : UIColor.white.withAlphaComponent(0.38)
        }
        washView.alpha = 0
        washView.isHidden = true
        container.addSubview(washView)

        let imageView = PPUniversalMirroredImageView()
        imageView.mirrorsWithoutTransition = isHomeFeedShelf
        imageView.translatesAutoresizingMaskIntoConstraints = isHomeFeedShelf
        imageView.clipsToBounds = true
        imageView.backgroundColor = .clear
        imageView.mirroredBackgroundImageView = backgroundImageView
        container.addSubview(imageView)

        if !isHomeFeedShelf {
            NSLayoutConstraint.activate([
                backgroundImageView.topAnchor.constraint(equalTo: container.topAnchor),
                backgroundImageView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                backgroundImageView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
                backgroundImageView.bottomAnchor.constraint(equalTo: container.bottomAnchor),

                washView.topAnchor.constraint(equalTo: container.topAnchor),
                washView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                washView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
                washView.bottomAnchor.constraint(equalTo: container.bottomAnchor),

                imageView.topAnchor.constraint(equalTo: container.topAnchor),
                imageView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                imageView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
                imageView.bottomAnchor.constraint(equalTo: container.bottomAnchor)
            ])
        }

        let haloLayer = CAGradientLayer()
        haloLayer.name = "PPUniversalTapHaloLayer"
        haloLayer.startPoint = CGPoint(x: 0.5, y: 0.5)
        haloLayer.endPoint = CGPoint(x: 1.0, y: 1.0)
        haloLayer.locations = [0.0, 0.48, 1.0]
        haloLayer.opacity = 0.0
        haloLayer.type = .radial
        container.layer.addSublayer(haloLayer)
        references.tapHaloLayer = haloLayer

        context.coordinator.backgroundImageView = backgroundImageView
        context.coordinator.washView = washView
        context.coordinator.imageView = imageView
        container.backgroundImageView = backgroundImageView
        container.washView = washView
        container.primaryImageView = imageView
        references.imageContainer = container
        references.imageView = imageView
        return container
    }

    func updateUIView(
        _ container: PPUniversalGradientView,
        context: Context
    ) {
        // Each representable owns its own image view, even during reuse.
        guard let imageView = context.coordinator.imageView else { return }
        if let mediaContainer = container as? PPUniversalMediaContainerView {
            mediaContainer.topCornerRadius = topCornerRadius
            mediaContainer.bottomCornerRadius = bottomCornerRadius
            mediaContainer.backgroundImageView =
                context.coordinator.backgroundImageView
            mediaContainer.washView = context.coordinator.washView
            mediaContainer.primaryImageView = imageView
        }
        if isHomeFeedShelf {
            references.imageContainer = container
            references.imageView = imageView
        }
        let fillsEmptyArea =
            contained && fillsEmptyAreaWithImageBackground
        let baseRequestSignature: String
        if isHomeFeedShelf, adaptiveProductMedia, imageLoader == nil,
           let imageURL, !imageURL.isEmpty, let cacheKey {
            // Changing a card label or placeholder must not restart a product
            // request. A new URL, thumbnail size or account still must.
            let width = dynamicTypeSize.isAccessibilitySize ? 320 : 240
            baseRequestSignature = "product|\(cacheKey)|\(imageURL)|home-\(width)x144"
        } else if let identity = homeServiceImageIdentity, let imageURL {
            // Home uses one of two fixed thumbnail sizes; geometry and theme
            // change the placeholder but do not change the requested image.
            let width = dynamicTypeSize.isAccessibilitySize ? 320 : 240
            baseRequestSignature = "\(identity)|\(imageURL)|home-\(width)x144"
        } else {
            baseRequestSignature = "\(signature)|\(String(describing: marketplaceThumbnailSize))"
        }
        // Both feeds may keep the same cell and URL across an account change.
        let requestScope = (isHomeFeedShelf || marketplaceThumbnailSize != nil) ? AppRemoteImagePipeline.bindingScope : nil
        let requestSignature = requestScope.map { "\($0.utf8.count):\($0)|\(baseRequestSignature)" } ?? baseRequestSignature
        let appearance = Coordinator.Appearance(
            signature: signature,
            aspectFit: usesAspectFitContainment,
            fillsBackground: fillsEmptyArea,
            faceFocus: focusesPetFace,
            adaptiveProductMedia: adaptiveProductMedia,
            placeholderID: placeholder.map { ObjectIdentifier($0) },
            placeholderSymbol: placeholderSystemImage
        )
        let requestChanged = context.coordinator.signature != requestSignature
        let appearanceChanged = context.coordinator.appearance != appearance
        let deferOffscreenShelfLoad = isHomeFeedShelf &&
            homeShelfCardOrdinal >= 4 &&
            homeVerticalScrollActive &&
            imageLoader == nil &&
            imageURL?.isEmpty == false
        let resumeDeferredLoad = context.coordinator.deferredForVerticalScroll && !deferOffscreenShelfLoad
        guard requestChanged || appearanceChanged || resumeDeferredLoad else { return }
        if isHomeFeedShelf { container.setNeedsLayout() }
        let resolvedPlaceholder = placeholder ?? UIImage(systemName: placeholderSystemImage)
        if appearanceChanged {
            let showingPreviousPlaceholder = context.coordinator.placeholder != nil &&
                imageView.image === context.coordinator.placeholder
            context.coordinator.appearance = appearance
            context.coordinator.placeholder = resolvedPlaceholder
            // Product placeholders use the same aspect-fit edge fill as loaded photos.
            imageView.adaptivePlaceholder = adaptiveProductMedia ? nil : resolvedPlaceholder
            imageView.adaptiveProductMedia = adaptiveProductMedia
            imageView.usesAspectFitContainment = usesAspectFitContainment
            imageView.contentMode = usesAspectFitContainment ? .scaleAspectFit : .scaleAspectFill
            imageView.configurePetFaceFocus(
                enabled: focusesPetFace,
                signature: signature,
                placeholder: resolvedPlaceholder
            )
            context.coordinator.setImageBackgroundVisible(fillsEmptyArea)
            if !requestChanged, showingPreviousPlaceholder {
                imageView.image = resolvedPlaceholder
            }
        }
        guard requestChanged || resumeDeferredLoad else { return }
        // A new lazy row can appear during a fling. Resolve the exact variant
        // before clearing pixels or deferring any cold work until scroll end.
        let targetSize = isHomeFeedShelf
            ? CGSize(width: dynamicTypeSize.isAccessibilitySize ? 320 : 240, height: 144)
            : (marketplaceThumbnailSize ?? container.bounds.size)
        if requestChanged {
            context.coordinator.signature = requestSignature
            context.coordinator.generation &+= 1
            context.coordinator.task?.cancel()
            context.coordinator.task = nil
            context.coordinator.imageView = imageView
        }
        if let requestScope, imageLoader == nil,
           let warm = AppRemoteImagePipeline.cachedThumbnail(urlString: imageURL, displaySize: targetSize),
           requestScope == AppRemoteImagePipeline.bindingScope {
            context.coordinator.deferredForVerticalScroll = false
            if adaptiveProductMedia { imageView.adaptivePlaceholder = nil }
            UIView.performWithoutAnimation {
                if imageView.image !== warm { imageView.image = warm }
                if let background = context.coordinator.backgroundImageView,
                   !background.isHidden, background.image !== warm { background.image = warm }
            }
            return
        }
        if requestChanged {
            let waitingForProduct = isHomeFeedShelf && adaptiveProductMedia &&
                imageLoader == nil && imageURL?.isEmpty == false
            // The reserved canvas is the loading state. A missing-photo glyph
            // belongs only to a missing URL or a completed failure.
            imageView.image = waitingForProduct ? nil : resolvedPlaceholder
            if deferOffscreenShelfLoad {
                context.coordinator.deferredForVerticalScroll = true
                return
            }
        }
        context.coordinator.deferredForVerticalScroll = false
        let generation = context.coordinator.generation
        let waitingForProduct = isHomeFeedShelf && adaptiveProductMedia &&
            imageLoader == nil && imageURL?.isEmpty == false

        if let imageLoader, !adaptiveProductMedia || imageURL?.isEmpty != false {
            imageLoader(imageView, imageURL, placeholder, container)
            imageView.contentMode = usesAspectFitContainment ? .scaleAspectFit : .scaleAspectFill
            context.coordinator.setImageBackgroundVisible(fillsEmptyArea)
            return
        }

        if let imageURL, !imageURL.isEmpty {
            let coordinator = context.coordinator
            coordinator.task = AppRemoteImagePipeline.load(
                urlString: imageURL,
                cacheKey: cacheKey,
                displaySize: targetSize,
                isPrefetch: isHomeFeedShelf && homeShelfCardOrdinal >= 6
            ) { [weak coordinator] image in
                guard let coordinator,
                      coordinator.signature == requestSignature,
                      coordinator.generation == generation,
                      requestScope == nil || AppRemoteImagePipeline.bindingScope == requestScope,
                      let targetView = coordinator.imageView else {
                    return
                }
                coordinator.task = nil
                guard let image else {
                    if waitingForProduct { targetView.image = coordinator.placeholder }
                    return
                }
                if adaptiveProductMedia { targetView.adaptivePlaceholder = nil }
                if isHomeFeedShelf || marketplaceThumbnailSize != nil {
                    // Feed scrolling already supplies movement. Avoid starting
                    // a compositor transition for every asynchronously loaded thumbnail.
                    UIView.performWithoutAnimation {
                        targetView.image = image
                        if isHomeFeedShelf && adaptiveProductMedia && !targetView.bounds.isEmpty {
                            // Only the adaptive edge canvas needs an atomic
                            // first-display settle; ordinary service/ad images
                            // never force a synchronous layout pass.
                            targetView.setNeedsLayout()
                            targetView.layoutIfNeeded()
                        }
                    }
                } else {
                    UIView.transition(
                    with: targetView,
                    duration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.18,
                    options: [.transitionCrossDissolve, .allowAnimatedContent]
                ) {
                    targetView.image = image
                    }
                }
                if let background = coordinator.backgroundImageView,
                   !background.isHidden, background.image !== image {
                    background.image = image
                }
            }
            return
        }
    }

    static func dismantleUIView(
        _ uiView: PPUniversalGradientView,
        coordinator: Coordinator
    ) {
        coordinator.task?.cancel()
        coordinator.task = nil
        coordinator.signature = nil
        coordinator.appearance = nil
        coordinator.deferredForVerticalScroll = false
        coordinator.imageView?.adaptiveProductMedia = false
        coordinator.imageView?.adaptivePlaceholder = nil
        coordinator.imageView = nil
        coordinator.backgroundImageView = nil
        coordinator.washView = nil
    }

    final class Coordinator {
        struct Appearance: Equatable {
            let signature: String
            let aspectFit: Bool
            let fillsBackground: Bool
            let faceFocus: Bool
            let adaptiveProductMedia: Bool
            let placeholderID: ObjectIdentifier?
            let placeholderSymbol: String
        }
        var appearance: Appearance?
        var signature: String?
        var deferredForVerticalScroll = false
        var generation: UInt = 0
        var task: AppRemoteImageTask?
        var placeholder: UIImage?
        weak var imageView: PPUniversalMirroredImageView?
        weak var backgroundImageView: UIImageView?
        weak var washView: UIView?

        private var backgroundVisible: Bool?

        func setImageBackgroundVisible(_ visible: Bool) {
            guard backgroundVisible != visible else { return }
            backgroundVisible = visible
            backgroundImageView?.isHidden = !visible
            washView?.isHidden = !visible
            backgroundImageView?.alpha = visible ? 0.24 : 0
            washView?.alpha = visible ? 1 : 0
            if visible {
                backgroundImageView?.image = imageView?.image
            } else {
                backgroundImageView?.image = nil
            }
        }
    }
}



// MARK: - Supporting Views

@available(iOS 16.0, *)
private struct PPUniversalPill: View {
    let text: String
    var systemImage: String? = nil
    let foreground: Color
    let background: Color
    let border: Color
    var fillWidth = false
    var calm = false

    var body: some View {
        HStack(spacing: 4) {
            if let systemImage, !systemImage.isEmpty {
                Image(systemName: systemImage)
                    .font(.system(size: 9.5, weight: .bold))
            }
            Text(text)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
        }
        .font(
            .custom(
                "Beiruti-Bold",
                size: 12,
                relativeTo: .caption
            )
        )
        .foregroundStyle(foreground)
        .padding(.horizontal, calm ? 10 : 9)
        .frame(minHeight: calm ? 27 : 26)
        .frame(maxWidth: fillWidth ? .infinity : nil)
        .background {
            if calm {
                Capsule(style: .continuous)
                    .fill(background)
            } else {
                RoundedRectangle(
                    cornerRadius: 11,
                    style: .continuous
                )
                .fill(background)
            }
        }
        .overlay(
            Group {
                if calm {
                    Capsule(style: .continuous)
                        .stroke(border, lineWidth: 0.65)
                } else {
                    RoundedRectangle(
                        cornerRadius: 11,
                        style: .continuous
                    )
                    .stroke(border, lineWidth: 0.75)
                }
            }
        )
    }
}

// MARK: - Universal commerce action

/// Only Universal Cell opts into this surface. The cart holder and iOS 15
/// compatibility cards continue using their own presentation and feedback.
@available(iOS 16.0, *)
private struct PPUniversalActionSurface: ViewModifier {
    let height: CGFloat
    let cornerRadius: CGFloat
    var failed = false
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let color: Color = failed ? .ppError : .ppPrimary
        content
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(color.opacity(scheme == .dark ? 0.13 : (failed ? 0.09 : 0.055)), in: shape)
            .overlay {
                if contrast == .increased || failed {
                    shape.strokeBorder(contrast == .increased ? Color.ppTextPrimary : color, lineWidth: 1)
                        .allowsHitTesting(false)
                }
            }
    }
}

@available(iOS 16.0, *)
private struct PPUniversalActionLabel: View {
    let title: String
    let symbol: String
    let height: CGFloat
    var busy = false
    var failed = false
    var filled = false
    var success = false
    var savedTint: Color? = nil
    @Environment(\.isEnabled) private var enabled
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) {
                text.lineLimit(1).fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 6)
                    .frame(maxWidth: .infinity)
                key
            }
            // Cede the key's column to type on narrow and accessibility cards.
            // Busy and failure always have a localized, non-color label.
            text
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.65)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity)
        }
        .modifier(PPUniversalActionSurface(height: height,
                                          cornerRadius: PPUniversalCardMetrics.actionCornerRadius,
                                          failed: failed))
        .frame(minHeight: PPUniversalCardMetrics.minimumTouchTarget)
        .contentShape(Rectangle())
    }

    private var text: some View {
        Text(verbatim: title)
            .font(.custom("Beiruti-Bold", size: 16, relativeTo: .callout))
            .foregroundColor(enabled || busy || success ? (savedTint ?? .ppTextPrimary) : .ppTextSecondary)
    }

    private var key: some View {
        Group {
            if busy && !reduceMotion {
                ProgressView().tint(savedTint ?? Color.ppTextPrimary)
            } else {
                Image(systemName: busy ? "hourglass" : symbol)
                    .font(.system(size: typeSize.isAccessibilitySize ? 20 : 16, weight: .semibold))
                    .foregroundStyle(filled && enabled ? Color.white :
                        (failed ? Color.ppError : (success ? Color.ppSuccess : (savedTint ?? Color.ppTextPrimary))))
            }
        }
        .frame(width: 36, height: min(36, height - 6))
        .background(filled && enabled && !busy ? Color.ppPrimary : Color.clear,
                    in: RoundedRectangle(cornerRadius: PPUniversalCardMetrics.actionKeyCornerRadius, style: .continuous))
        .frame(width: PPUniversalCardMetrics.minimumTouchTarget)
        .accessibilityHidden(true)
    }
}

@available(iOS 16.0, *)
private struct PPUniversalCartControl: View {
    let quantity: Int
    let canIncrease: Bool
    let phase: PPUniversalCartPhase
    let height: CGFloat
    let cornerRadius: CGFloat
    let quantityValue: (Int) -> String
    let add: () -> Void
    let increase: () -> Void
    let decrease: () -> Void
    let clearConfirmation: (UUID) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var direction
    @AccessibilityFocusState(for: .voiceOver) private var quantityFocused: Bool

    // Cart notifications can arrive before the host completion, including
    // local deletion before rollback. Keep the prior controls until resolved.
    private var count: Int {
        if case let .pending(_, previous, _) = phase { return previous }
        return quantity
    }

    private var title: String {
        if phase.pending { return PPAccessoryViewerL10n.text("accessory_view_adding_to_cart") }
        return PPAccessoryViewerL10n.text(phase == .failed ? "Retry" : "addToCart")
    }

    var body: some View {
        Group {
            if count == 0 {
                Button(action: add) {
                    PPUniversalActionLabel(title: title, symbol: phase == .failed ? "arrow.clockwise" : "plus",
                                           height: height, busy: phase.pending, failed: phase == .failed,
                                           filled: phase == .idle)
                }
                .disabled(!canIncrease || phase.pending)
                .accessibilityLabel(title)
                .accessibilityHint(phase.pending ? "" : PPAccessoryViewerL10n.text(
                    phase == .failed ? "accessory_view_add_retry_hint" : "accessory_view_add_to_cart_hint"))
            } else {
                HStack(spacing: 0) {
                    step(increment: false)
                    quantityStatus
                    step(increment: true)
                }
                .modifier(PPUniversalActionSurface(height: height, cornerRadius: cornerRadius, failed: phase == .failed))
                .accessibilityElement(children: .contain)
            }
        }
        .buttonStyle(PPProductCardButtonStyle())
        .frame(height: height)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: count > 0)
    }

    private var confirmationVisible: Bool {
        if case .confirmed = phase { return true }
        return false
    }

    private var quantityStatus: some View {
        let locale = Locale(identifier: direction == .rightToLeft ? "ar" : "en")
        let digits = count.formatted(.number.grouping(.never).locale(locale))
        return Text(verbatim: digits)
            .font(.system(.headline, design: .rounded).weight(.bold))
            .monospacedDigit()
            .foregroundStyle(Color.ppTextPrimary)
            .lineLimit(1)
            .minimumScaleFactor(0.55)
            .padding(.horizontal, phase == .failed || confirmationVisible ? 13 : 0)
            .id(count)
            .transition(reduceMotion ? .identity : .opacity)
            .frame(maxWidth: .infinity, minHeight: PPUniversalCardMetrics.minimumTouchTarget)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: count)
            .overlay(alignment: .leading) {
                if case let .confirmed(id) = phase {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Color.ppSuccess)
                        .accessibilityHidden(true)
                        .task(id: id) {
                            quantityFocused = true
                            do { try await Task.sleep(nanoseconds: 650_000_000) }
                            catch { return }
                            clearConfirmation(id)
                        }
                } else if phase == .failed {
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Color.ppError)
                        .accessibilityHidden(true)
                }
            }
            .accessibilityLabel(PPAccessoryViewerL10n.text(confirmationVisible ? "AddedToCart" : "a11y_cart_qty_stepper"))
            .accessibilityValue(quantityValue(count))
            .accessibilityHint(statusHint)
            .accessibilityFocused($quantityFocused)
            .accessibilityAdjustableAction { action in
                guard !phase.pending else { return }
                switch action {
                case .increment: if canIncrease { increase() }
                case .decrement: decrease()
                @unknown default: break
                }
            }
    }

    private var statusHint: String {
        if phase.pending { return PPAccessoryViewerL10n.text("accessory_view_updating_cart_quantity") }
        if phase == .failed { return PPAccessoryViewerL10n.text("accessory_view_cart_quantity_update_failed") }
        if !canIncrease { return PPAccessoryViewerL10n.text("pet_care_viewer_cart_limit_copy") }
        return PPAccessoryViewerL10n.text("accessory_view_quantity_adjust_hint")
    }

    private func step(increment: Bool) -> some View {
        let remove = !increment && count == 1
        let enabled = !phase.pending && (!increment || canIncrease)
        let label = increment ? "a11y_btn_increase_qty" : (remove ? "a11y_btn_remove_cart_item" : "a11y_btn_decrease_qty")
        let busy: Bool
        if case let .pending(_, previous, target) = phase {
            busy = increment == (target > previous)
        } else {
            busy = false
        }
        return Button(action: increment ? increase : decrease) {
            Group {
                if busy && !reduceMotion {
                    ProgressView().tint(Color.ppTextPrimary)
                } else {
                    Image(systemName: busy ? "hourglass" : (increment ? "plus" : (remove ? "trash" : "minus")))
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(enabled ? (increment ? Color.white : Color.ppTextPrimary) : Color.ppTextSecondary)
                }
            }
            .frame(width: 36, height: min(36, height - 6))
            .background(increment && enabled ? Color.ppPrimary : Color.clear,
                        in: RoundedRectangle(cornerRadius: PPUniversalCardMetrics.actionKeyCornerRadius, style: .continuous))
            .frame(width: PPUniversalCardMetrics.minimumTouchTarget,
                   height: max(height, PPUniversalCardMetrics.minimumTouchTarget))
            .contentShape(Rectangle())
        }
        .disabled(!enabled)
        .accessibilityLabel(PPAccessoryViewerL10n.text(busy ? "accessory_view_updating_cart_quantity" : label))
        .accessibilityValue(quantityValue(count))
        .accessibilityHint(increment && !canIncrease ? PPAccessoryViewerL10n.text("pet_care_viewer_cart_limit_copy") : "")
    }
}

@available(iOS 15.0, *)
private struct PPUniversalProviderRowButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.72 : 1.0)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

@available(iOS 16.0, *)
private struct PPUniversalScaleButtonStyle: ButtonStyle {
    var isProductCart = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ViewBuilder
    func makeBody(configuration: Configuration) -> some View {
        if isProductCart {
            configuration.label
                .modifier(PPProductCardPressFeedback(isPressed: configuration.isPressed))
        } else {
            configuration.label
            .scaleEffect(
                configuration.isPressed && !reduceMotion ? 0.96 : 1
            )
            .opacity(configuration.isPressed ? 0.90 : 1)
            .animation(
                reduceMotion
                    ? .easeOut(duration: 0.06)
                    : .spring(response: 0.22, dampingFraction: 0.80),
                value: configuration.isPressed
            )
        }
    }
}

@available(iOS 16.0, *)
private struct PPUniversalSkeletonCard: View {
    let horizontal: Bool
    let catalog: Bool
    let cardRadius: CGFloat
    let mediaTopRadius: CGFloat
    let mediaBottomRadius: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Group {
            if horizontal {
                HStack(spacing: 14) {
                    skeletonMedia
                        .frame(width: 138)
                    horizontalSkeletonBody
                }
                .padding(12)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    skeletonMedia
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(5)

                    verticalSkeletonBody
                        .layoutPriority(1)
                        .padding(.horizontal, 12)
                        .padding(.top, 8)
                        .padding(.bottom, 12)
                }
            }
        }
        .background(
            RoundedRectangle(
                cornerRadius: cardRadius,
                style: .continuous
            )
            .fill(
                Color.ppForeground
            )
        )
        .overlay(
            RoundedRectangle(
                cornerRadius: cardRadius,
                style: .continuous
            )
            .stroke(
                Color.ppSurfaceBorder.opacity(colorScheme == .dark ? 0.62 : 0.72),
                lineWidth: 0.6
            )
        )
        .modifier(PPUniversalShimmer(enabled: !reduceMotion))
        .accessibilityHidden(true)
    }

    private var skeletonMedia: some View {
        let shape = PPUniversalMediaRoundedShape(
            topRadius: mediaTopRadius,
            bottomRadius: mediaBottomRadius
        )
        return shape
            .fill(
                LinearGradient(
                    colors: [
                        skeletonColor.opacity(0.58),
                        skeletonColor.opacity(0.92),
                        skeletonColor.opacity(0.62)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay(
                shape
                    .strokeBorder(Color.primary.opacity(0.035), lineWidth: 0.5)
            )
            .frame(maxHeight: .infinity)
    }

    private var verticalSkeletonBody: some View {
        VStack(alignment: .leading, spacing: 6) {
            skeletonBar(width: catalog ? 0.70 : 0.76, height: 12)
            skeletonBar(width: catalog ? 0.48 : 0.54, height: 9)
            if catalog {
                HStack {
                    Capsule().fill(skeletonColor).frame(width: 46, height: 18)
                    Spacer(minLength: 8)
                    Capsule().fill(skeletonColor).frame(width: 48, height: 10)
                }
                .padding(.vertical, 2)
                RoundedRectangle(cornerRadius: PPUniversalCardMetrics.actionCornerRadius, style: .continuous)
                    .fill(skeletonColor)
                    .frame(height: PPUniversalCardMetrics.minimumTouchTarget)
            } else {
                skeletonBar(width: 0.50, height: 16).padding(.top, 2)
                skeletonBar(width: 0.92, height: 34).padding(.top, 3)
                HStack(spacing: 6) {
                    Capsule().fill(skeletonColor).frame(width: 74, height: 16)
                    Spacer(minLength: 0)
                }
                .padding(.top, 3)
            }
        }
        .frame(maxWidth: .infinity, alignment: .bottomLeading)
    }

    private var horizontalSkeletonBody: some View {
        VStack(alignment: .leading, spacing: 8) {
            skeletonBar(width: 0.85, height: 14)
            skeletonBar(width: 0.60, height: 11)

            Spacer(minLength: 4)

            HStack {
                Capsule()
                    .fill(skeletonColor)
                    .frame(width: 64, height: 16)
                Spacer()
                Capsule()
                    .fill(skeletonColor)
                    .frame(width: 34, height: 20)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func skeletonBar(
        width: CGFloat,
        height: CGFloat
    ) -> some View {
        GeometryReader { proxy in
            Capsule()
                .fill(skeletonColor)
                .frame(width: proxy.size.width * width, height: height)
        }
        .frame(height: height)
    }

    private var skeletonColor: Color {
        colorScheme == .dark
            ? .white.opacity(0.075)
            : .black.opacity(0.036)
    }
}

@available(iOS 16.0, *)
private struct PPUniversalShimmer: ViewModifier {
    let enabled: Bool
    @State private var phase: CGFloat = -1.1

    func body(content: Content) -> some View {
        content
            .overlay {
                if enabled {
                    GeometryReader { proxy in
                        LinearGradient(
                            colors: [
                                .clear,
                                .white.opacity(0.12),
                                .clear
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(width: proxy.size.width * 0.44)
                        .rotationEffect(.degrees(12))
                        .offset(x: proxy.size.width * phase)
                    }
                    .clipped()
                    .allowsHitTesting(false)
                }
            }
            .onAppear {
                guard enabled else {
                    return
                }
                withAnimation(
                    .linear(duration: 1.45)
                    .repeatForever(autoreverses: false)
                ) {
                    phase = 2
                }
            }
    }
}

enum PPUniversalHaptics {
    static func light() {
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.prepare()
        generator.impactOccurred(intensity: 0.68)
    }

    static func medium() {
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.prepare()
        generator.impactOccurred(intensity: 0.78)
    }
}

// MARK: - Shared Context Actions

@available(iOS 16.0, *)
private enum PPUniversalCardContextActionKind: Hashable {
    case viewDetails
    case favorite
    case share
    case addToCart
    case visibility
    case report
    case saveForLater
}

@available(iOS 16.0, *)
private struct PPUniversalCardContextAction: Identifiable {
    let kind: PPUniversalCardContextActionKind
    let title: String
    let systemImage: String
    var attributes: UIMenuElement.Attributes = []

    var id: PPUniversalCardContextActionKind {
        kind
    }
}

@available(iOS 16.0, *)
private struct PPUniversalCardDirectActionSurface: ViewModifier {
    @ObservedObject var store: PPUniversalCardStore

    @ViewBuilder
    func body(content: Content) -> some View {
        let actions = store.contextActions()
        let presentedContext = store.context
        let presentedID = store.model.id
        if actions.isEmpty {
            content
        } else {
            content
                .contextMenu {
                    ForEach(actions) { action in
                        Button(
                            role: action.attributes.contains(.destructive)
                                ? .destructive
                                : nil
                        ) {
                            guard store.context == presentedContext, store.model.id == presentedID else { return }
                            store.performContextAction(action.kind)
                        } label: {
                            Label(action.title, systemImage: action.systemImage)
                        }
                    }
                }
                .accessibilityActions {
                    ForEach(actions) { action in
                        Button(action.title) {
                            guard store.context == presentedContext, store.model.id == presentedID else { return }
                            store.performContextAction(action.kind)
                        }
                    }
                }
        }
    }
}

// MARK: - UICollectionView Bridge

@available(iOS 16.0, *)
@objc(PPUniversalCardHostingCell)
public final class PPUniversalCardHostingCell: UICollectionViewCell, UIContextMenuInteractionDelegate, PPUniversalMoveToCartHandling {
    @objc public static let bridgeReuseIdentifier = "PPUniversalCell"

    private static let serviceSizingCache: NSCache<NSString, NSNumber> = {
        let cache = NSCache<NSString, NSNumber>()
        cache.countLimit = 160
        return cache
    }()

    private static let discoverySizingCache: NSCache<NSString, NSNumber> = {
        let cache = NSCache<NSString, NSNumber>()
        cache.countLimit = 256
        return cache
    }()

    /// Uses the same intrinsic discovery composition as the visible Pinterest
    /// cell. Measurement does not load artwork, favorites or owner profiles.
    @objc(discoveryFittingHeightForViewModel:width:contentSizeCategory:dataViewPresentation:)
    public static func discoveryFittingHeight(
        for viewModel: PPUniversalCellViewModel,
        width: CGFloat,
        contentSizeCategory: String,
        dataViewPresentation: Bool
    ) -> CGFloat {
        guard width.isFinite, width > 32 else { return 320 }
        let isAdvertisement = PPUniversalCellSwiftUIBridge.isAdvertisementViewModel(viewModel)
        let isFood = viewModel.modelContext == .forFood || (viewModel.modelObject as? PetAccessory)?.isFood == true
        let isAccessory = viewModel.modelContext == .forMarket ||
            viewModel.modelContext == .forContextAccessory ||
            (viewModel.modelObject is PetAccessory) ||
            PPUniversalCellSwiftUIBridge.isAccessoryViewModel(viewModel) ||
            PPUniversalCellSwiftUIBridge.usesQuantityControl(for: viewModel)
        let isSavedForLater = viewModel.modelContext == .forSavedForLater
        guard isAdvertisement || isFood || isAccessory || isSavedForLater, !viewModel.isSkeleton else {
            return width + (serviceDynamicTypeSize(contentSizeCategory).isAccessibilitySize ? 320 : 160)
        }
        let snapshot = PPUniversalLegacyCardSnapshot(
            viewModel: viewModel, delegate: nil, context: viewModel.modelContext,
            layoutMode: .cellLayoutModePinterest, discountMode: .badge,
            hideTopBadge: false, showsSubtitle: true, dataViewPresentation: dataViewPresentation
        )
        let model = snapshot.model
        let isSold = (viewModel.modelObject as? PetAd)?.isSold ?? false
        var keyParts: [String] = []
        keyParts.append("discovery-v6")
        let isCareMedicine = viewModel.modelType == "VetMedicineModel"
        keyParts.append(String(isCareMedicine))
        if let listed = viewModel.careListedSpeciesText {
            keyParts.append(listed)
            keyParts.append(viewModel.availabilityText)
            keyParts.append(String(viewModel.careListingAvailable))
        }
        keyParts.append(model.id)
        keyParts.append(String(describing: width))
        keyParts.append(contentSizeCategory)
        keyParts.append(String(dataViewPresentation))
        keyParts.append(String(PPUniversalCellSwiftUIBridge.isRightToLeft()))
        keyParts.append(String(describing: snapshot.context))
        keyParts.append(model.title)
        keyParts.append(model.subtitle ?? "")
        keyParts.append(String(describing: model.price))
        keyParts.append(String(describing: model.originalPrice))
        keyParts.append(model.priceText ?? "")
        keyParts.append(model.currencyCode)
        keyParts.append(model.discountText ?? "")
        keyParts.append(model.variantInfoText ?? "")
        keyParts.append(model.availability?.text ?? "")
        keyParts.append(model.availability?.metaText ?? "")
        keyParts.append(String(describing: model.gender))
        keyParts.append(model.reasonText ?? "")
        keyParts.append(model.badgeText ?? "")
        keyParts.append(String(describing: model.preferredAspectRatio))
        keyParts.append(String(model.usesQuantityControl))
        keyParts.append(String(model.requiresVariantSelection))
        keyParts.append(String(model.quantity))
        keyParts.append(String(describing: model.stock))
        keyParts.append(String(model.isSkeleton))
        keyParts.append(String(isSold))
        let key = keyParts.map { "\($0.utf8.count):\($0)" }.joined() as NSString
        if let cached = discoverySizingCache.object(forKey: key) { return CGFloat(cached.doubleValue) }
        let measurementStore = PPUniversalCardStore(
            model: model, context: snapshot.context, layout: .pinterest,
            discountStyle: snapshot.discountStyle, palette: isCareMedicine ? .petCare : .purePets, actions: .init()
        )
        measurementStore.usesCarePalette = isCareMedicine
        measurementStore.viewModel = viewModel
        measurementStore.isHomePresentation = false
        let root = PPUniversalCardRenderer(
            store: measurementStore, usesIntrinsicDiscoveryHeight: true, isMeasuring: true
        )
        .environment(\.dynamicTypeSize, serviceDynamicTypeSize(contentSizeCategory))
        .environment(\.layoutDirection, measurementStore.isRightToLeft ? .rightToLeft : .leftToRight)
        .fixedSize(horizontal: false, vertical: true)
        .transaction { $0.disablesAnimations = true }
        let controller = UIHostingController(rootView: root)
        let size = controller.sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude))
        let height = size.height.isFinite && size.height > 0 ? ceil(size.height) + 2 : 320
        discoverySizingCache.setObject(NSNumber(value: Double(height)), forKey: key)
        return height
    }

    /// Measures the exact Nova carousel card composition (home presentation +
    /// Nova 2-line description + optional provider header + homeMediaHeight + CTA)
    /// without starting network, artwork, favorite, or owner reads.
    @objc(novaFittingHeightForViewModel:context:width:contentSizeCategory:)
    public static func novaFittingHeight(
        for viewModel: PPUniversalCellViewModel,
        context: PPCellContext,
        width: CGFloat,
        contentSizeCategory: String
    ) -> CGFloat {
        let isAccessibility = serviceDynamicTypeSize(contentSizeCategory).isAccessibilitySize
        guard width.isFinite, width > 32 else { return isAccessibility ? 472 : 338 }
        if context == .forServices {
            return serviceFittingHeight(
                for: viewModel,
                width: width,
                contentSizeCategory: contentSizeCategory
            )
        }
        let snapshot = PPUniversalLegacyCardSnapshot(
            viewModel: viewModel,
            delegate: nil,
            context: context,
            layoutMode: .cellLayoutModeMarket,
            discountMode: .badge,
            hideTopBadge: false,
            showsSubtitle: true,
            dataViewPresentation: false
        )
        let model = snapshot.model
        let novaDescription = PPUniversalCellSwiftUIBridge.descriptionText(for: viewModel)
        let showProviders = UserDefaults.standard.bool(forKey: "PPShowProductProviders")
        let userShowProviders = UserDefaults.standard.object(forKey: "PPUserShowProductProviders") == nil
            ? true
            : UserDefaults.standard.bool(forKey: "PPUserShowProductProviders")
        let isSold = (viewModel.modelObject as? PetAd)?.isSold ?? false
        var keyParts: [String] = [
            "nova-v1",
            model.id,
            String(describing: Int(round(width))),
            contentSizeCategory,
            String(PPUniversalCellSwiftUIBridge.isRightToLeft()),
            String(describing: snapshot.context),
            String(showProviders && userShowProviders),
            model.title,
            novaDescription ?? "",
            model.subtitle ?? "",
            String(describing: model.price),
            String(describing: model.originalPrice),
            model.priceText ?? "",
            model.discountText ?? "",
            model.variantInfoText ?? "",
            model.availability?.text ?? "",
            model.availability?.metaText ?? "",
            String(describing: model.gender),
            model.badgeText ?? "",
            String(model.usesQuantityControl),
            String(model.requiresVariantSelection),
            String(model.isSkeleton),
            String(isSold),
        ]
        let key = keyParts.map { "\($0.utf8.count):\($0)" }.joined() as NSString
        if let cached = discoverySizingCache.object(forKey: key) {
            return CGFloat(cached.doubleValue)
        }

        let resolvedLayout: PPUniversalCardLayout =
            (snapshot.context == .adopt || snapshot.context == .vets) ? .pinterest : .market
        let measurementStore = PPUniversalCardStore(
            model: model,
            context: snapshot.context,
            layout: resolvedLayout,
            discountStyle: snapshot.discountStyle,
            palette: .purePets,
            actions: .init(),
            initialIsHomePresentation: true,
            initialIsNovaPresentation: true,
            initialNovaDescriptionText: novaDescription
        )
        measurementStore.viewModel = viewModel
        let root = PPUniversalCardRenderer(
            store: measurementStore,
            usesIntrinsicDiscoveryHeight: true,
            isMeasuring: true
        )
        .environment(\.dynamicTypeSize, serviceDynamicTypeSize(contentSizeCategory))
        .environment(\.layoutDirection, measurementStore.isRightToLeft ? .rightToLeft : .leftToRight)
        .fixedSize(horizontal: false, vertical: true)
        .transaction { $0.disablesAnimations = true }

        let controller = UIHostingController(rootView: root)
        let size = controller.sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude))
        let fallback: CGFloat = isAccessibility ? 472 : 338
        // Add 4pt vertical buffer so discoveryCardLayout's pinned CTA never clips or scrolls unnecessarily.
        let height = size.height.isFinite && size.height > 120 ? ceil(size.height) + 4 : fallback
        discoverySizingCache.setObject(NSNumber(value: Double(height)), forKey: key)
        return height
    }

    /// Measures the actual service composition without starting image or
    /// favorite reads. Fixed-height UIKit grids can adopt this only for services.
    @objc(serviceFittingHeightForViewModel:width:contentSizeCategory:)
    public static func serviceFittingHeight(
        for viewModel: PPUniversalCellViewModel,
        width: CGFloat,
        contentSizeCategory: String
    ) -> CGFloat {
        guard viewModel.modelContext == .forServices, width.isFinite, width > 32 else { return 320 }
        let snapshot = PPUniversalLegacyCardSnapshot(
            viewModel: viewModel, delegate: nil, context: .forServices,
            layoutMode: .cellLayoutModePinterest, discountMode: .plain,
            hideTopBadge: false, showsSubtitle: false, dataViewPresentation: false
        )
        let note = PPUniversalServiceNote(
            model: snapshot.model,
            service: viewModel.modelObject as? ServiceModel,
            isRightToLeft: PPUniversalCellSwiftUIBridge.isRightToLeft()
        )
        // Length prefixes keep provider text from colliding with key separators.
        let keyParts = [
            snapshot.model.id, String(describing: width), contentSizeCategory,
            note.title, note.category, note.symbol, note.description, note.price, note.availability, note.rating ?? "", note.reviews,
            snapshot.model.reasonText ?? "", snapshot.model.badgeText ?? "",
            snapshot.model.imageURL?.absoluteString ?? "", String(viewModel.image != nil),
            String(snapshot.model.isOwner), String(snapshot.model.isSkeleton), String(snapshot.showsFavorite),
            String(PPUniversalCellSwiftUIBridge.isRightToLeft())
        ]
        let key = keyParts.map { "\($0.utf8.count):\($0)" }.joined() as NSString
        if let cached = serviceSizingCache.object(forKey: key) { return CGFloat(cached.doubleValue) }

        let measurementStore = PPUniversalCardStore(
            model: snapshot.model, context: .services, layout: .market,
            discountStyle: .inline, palette: .purePets, actions: .init()
        )
        measurementStore.viewModel = viewModel
        measurementStore.showsFavorite = snapshot.showsFavorite
        let root = PPUniversalServiceCard(
            store: measurementStore, ownerName: nil, ownerAvatarURL: nil, ownerRating: 0,
            isMeasuring: true
        )
        .environment(\.dynamicTypeSize, serviceDynamicTypeSize(contentSizeCategory))
        .environment(\.layoutDirection, measurementStore.isRightToLeft ? .rightToLeft : .leftToRight)
        .padding(.horizontal, 3).padding(.vertical, 2)
        .fixedSize(horizontal: false, vertical: true)
        .transaction { $0.disablesAnimations = true }
        let controller = UIHostingController(rootView: root)
        let fitting = controller.sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude))
        let height = fitting.height.isFinite && fitting.height > 0 ? ceil(fitting.height) + 2 : 320
        serviceSizingCache.setObject(NSNumber(value: Double(height)), forKey: key)
        return height
    }

    private static func serviceDynamicTypeSize(_ rawValue: String) -> DynamicTypeSize {
        switch UIContentSizeCategory(rawValue: rawValue) {
        case .extraSmall: return .xSmall
        case .small: return .small
        case .medium: return .medium
        case .extraLarge: return .xLarge
        case .extraExtraLarge: return .xxLarge
        case .extraExtraExtraLarge: return .xxxLarge
        case .accessibilityMedium: return .accessibility1
        case .accessibilityLarge: return .accessibility2
        case .accessibilityExtraLarge: return .accessibility3
        case .accessibilityExtraExtraLarge: return .accessibility4
        case .accessibilityExtraExtraExtraLarge: return .accessibility5
        default: return .large
        }
    }

    private let store: PPUniversalCardStore
    private var bridgeViewModel: PPUniversalCellViewModel?
    private var bridgeImageLoader: PPImageLoader?
    private var moveToCartHandler: ((PPUniversalCellViewModel) -> Void)?
    private let fallbackImageView = UIImageView()
    private let fallbackImageContainer = PPUniversalGradientView()
    private var contextMenuInteraction: UIContextMenuInteraction?
    private var observers: [NSObjectProtocol] = []

    @objc public weak var delegate: PPUniversalCellDelegate? {
        didSet {
            store.updatePresentationHost(delegate)
        }
    }

    @objc public var indexPath: IndexPath? {
        didSet {
            bridgeViewModel?.indexPath = indexPath
        }
    }

    @objc public var context: PPCellContext = .forAds
    @objc public var layoutMode: PPManagerCellLayoutMode = .cellLayoutModeNil
    @objc public var discountStyle: PPDiscountStyle = .badge

    @objc public var onTap: (() -> Void)? {
        didSet {
            store.cardTap = onTap
        }
    }

    public var onQuantityChange: ((Int) -> Void)? {
        didSet {
            store.quantityChange = onQuantityChange
        }
    }

    @objc public var hideTopBadge = false {
        didSet {
            reconfigureIfNeeded()
        }
    }

    @objc public var showsSubtitle = false {
        didSet {
            reconfigureIfNeeded()
        }
    }

    @objc public var forceShowsOwnerMenuButton = false {
        didSet {
            reconfigureIfNeeded()
        }
    }

    @objc public var userBordersV2 = true {
        didSet {
            store.userBordersV2 = userBordersV2
        }
    }

    /// Marketplace browser surfaces set this explicitly because layout
    /// normalization differs from embedded carousels that reuse the same API.
    @objc public var dataViewPresentation = false {
        didSet {
            reconfigureIfNeeded()
        }
    }

    @objc public var isHomePresentation = false {
        didSet {
            store.isHomePresentation = isHomePresentation
            reconfigureIfNeeded()
        }
    }

    @objc public var usesCarePalette = false {
        didSet {
            reconfigureIfNeeded()
        }
    }

    @objc public var quantity: Int {
        store.quantity
    }

    @objc public var imageView: UIImageView {
        get {
            store.uiReferences.imageView  ?? fallbackImageView
        }
        set {
            fallbackImageView.image = newValue.image
        }
    }

    @objc public var imageContainer: PPUniversalGradientView {
        get {
            store.uiReferences.imageContainer ?? fallbackImageContainer
        }
        set {
            fallbackImageContainer.backgroundColor = newValue.backgroundColor
        }
    }

    public override init(frame: CGRect) {
        let initialModel = PPUniversalCardModel(
            id: "initial-placeholder",
            title: "",
            isSkeleton: true
        )
        let initialStore = PPUniversalCardStore(
            model: initialModel,
            context: .market,
            layout: .market,
            discountStyle: .badge,
            palette: .purePets,
            actions: .init()
        )
        store = initialStore
        super.init(frame: frame)

        backgroundColor = .clear
        contentView.backgroundColor = .clear
        clipsToBounds = false
        contentView.clipsToBounds = false
        isAccessibilityElement = false

        contentConfiguration = UIHostingConfiguration {
            PPUniversalCardRenderer(store: initialStore)
        }
        .margins(.all, 0)

        var background = UIBackgroundConfiguration.clear()
        background.backgroundColor = .clear
        backgroundConfiguration = background

        installObservers()
        installFocusPreviewInteraction()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError(
            "PPUniversalCardHostingCell must be created programmatically."
        )
    }

    deinit {
        clearObservers()
    }

    @objc public static func reuseIdentifier() -> String {
        bridgeReuseIdentifier
    }

    @objc public func stopMediaPlayback() {
        store.stopMediaPlayback()
    }

    @objc public func refreshThemeAppearance() {
        semanticContentAttribute =
            PPUniversalCellSwiftUIBridge.isRightToLeft()
                ? .forceRightToLeft
                : .forceLeftToRight
        store.refreshEnvironment()
    }

    @objc public func setQuantity(
        _ quantity: Int,
        animated: Bool
    ) {
        store.setQuantity(
            quantity,
            animated: animated
        )
    }

    @objc public func refreshCartQuantity() {
        store.refreshCartQuantity()
    }

    @objc public func collapseStepper(_ animated: Bool) {
        store.collapseStepper(animated: animated)
    }

    @objc(
        applyViewModel:context:layoutMode:discountMode:imageLoader:
    )
    public func applyViewModel(
        _ viewModel: PPUniversalCellViewModel,
        context: PPCellContext,
        layoutMode: PPManagerCellLayoutMode,
        discountMode: PPDiscountStyle,
        imageLoader: PPImageLoader?
    ) {
        bridgeViewModel = viewModel
        bridgeImageLoader = imageLoader
        self.context = context
        self.layoutMode = layoutMode
        self.discountStyle = discountMode
        indexPath = viewModel.indexPath
        store.delegate = delegate
        store.cardTap = onTap
        if isHomePresentation {
            store.isHomePresentation = true
        }
        configureStore()
    }

    @objc(setMoveToCartHandler:)
    public func setMoveToCartHandler(_ handler: @escaping (PPUniversalCellViewModel) -> Void) {
        moveToCartHandler = handler
        store.actions.onMoveToCart = { [weak self] _ in
            guard let self, let viewModel = self.bridgeViewModel else { return }
            self.moveToCartHandler?(viewModel)
        }
    }

    @objc(setSavedForLaterActionState:blocked:)
    public func setSavedForLaterActionState(_ operation: String?, blocked: Bool) {
        store.savedForLaterPendingOperation = operation
        store.isSavedForLaterActionBlocked = blocked
    }

    public override func prepareForReuse() {
        super.prepareForReuse()
        clearObservers()
        bridgeViewModel = nil
        bridgeImageLoader = nil
        moveToCartHandler = nil
        store.actions.onMoveToCart = nil
        delegate = nil
        indexPath = nil
        onTap = nil
        onQuantityChange = nil
        context = .forAds
        layoutMode = .cellLayoutModeNil
        discountStyle = .badge
        hideTopBadge = false
        showsSubtitle = false
        forceShowsOwnerMenuButton = false
        userBordersV2 = true
        dataViewPresentation = false
        isHomePresentation = false
        usesCarePalette = false
        transform = .identity
        alpha = 1
        contentView.transform = .identity
        accessibilityCustomActions = nil
        contentView.accessibilityCustomActions = nil
        store.resetForReuse()
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            store.stopMediaPlayback()
        }
    }

    public override var isHighlighted: Bool {
        didSet {
            store.isHighlighted = isHighlighted
        }
    }

    public override var isSelected: Bool {
        didSet {
            store.isSelected = isSelected
        }
    }

    public override func traitCollectionDidChange(
        _ previousTraitCollection: UITraitCollection?
    ) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.hasDifferentColorAppearance(
            comparedTo: traitCollection
        ) == true {
            refreshThemeAppearance()
        }
    }

    private func reconfigureIfNeeded() {
        guard bridgeViewModel != nil else {
            return
        }
        bridgeViewModel?.refreshLocalizedContent()
        configureStore()
    }

    private func configureStore() {
        guard let bridgeViewModel else {
            return
        }
        clearObservers()
        installObservers()
        store.configure(
            viewModel: bridgeViewModel,
            context: context,
            layout: layoutMode,
            discountStyle: discountStyle,
            imageLoader: bridgeImageLoader,
            hideTopBadge: hideTopBadge,
            showsSubtitle: showsSubtitle,
            forceShowsOwnerMenuButton: forceShowsOwnerMenuButton,
            dataViewPresentation: dataViewPresentation,
            usesCarePalette: usesCarePalette
        )
        updateAccessibilityContextActions()
    }

    private func installFocusPreviewInteraction() {
        let interaction = UIContextMenuInteraction(delegate: self)
        addInteraction(interaction)
        contextMenuInteraction = interaction
    }

    private func updateAccessibilityContextActions() {
        let actions = store.contextActions()
        let customActions = actions.map { action in
            UIAccessibilityCustomAction(name: action.title) { [weak self] _ in
                self?.store.performContextAction(action.kind)
                return true
            }
        }
        accessibilityCustomActions = customActions
        contentView.accessibilityCustomActions = customActions
    }

    public func contextMenuInteraction(
        _ interaction: UIContextMenuInteraction,
        configurationForMenuAtLocation location: CGPoint
    ) -> UIContextMenuConfiguration? {
        let actions = store.contextActions()
        let presentedContext = store.context
        let presentedID = store.model.id
        guard !actions.isEmpty else {
            return nil
        }

        store.showsOwnerRow = true
        store.isContextFocused = true

        return UIContextMenuConfiguration(
            identifier: bridgeViewModel?.modelID as NSString?,
            previewProvider: nil
        ) { [weak self] _ in
            guard let self else {
                return nil
            }
            let menuActions = actions.map { item in
                let action = UIAction(
                    title: item.title,
                    image: UIImage(systemName: item.systemImage),
                    attributes: item.attributes
                ) { [weak self] _ in
                    guard let self else { return }
                    guard store.context == presentedContext, store.model.id == presentedID else { return }
                    store.performContextAction(item.kind)
                }
                if #available(iOS 16.0, *) {
                    if let customFont = UIFont(name: "Beiruti-Medium", size: 16.0) {
                        let attrString = NSAttributedString(
                             string: item.title,
                             attributes: [.font: customFont]
                        )
                        action.setValue(attrString, forKey: "attributedTitle")
                    }
                }
                return action
            }
            return UIMenu(title: "", options: .displayInline, children: menuActions)
        }
    }

    public func contextMenuInteraction(
        _ interaction: UIContextMenuInteraction,
        previewForHighlightingMenuWithConfiguration configuration: UIContextMenuConfiguration
    ) -> UITargetedPreview? {
        contextMenuTargetedPreview()
    }

    public func contextMenuInteraction(
        _ interaction: UIContextMenuInteraction,
        previewForDismissingMenuWithConfiguration configuration: UIContextMenuConfiguration
    ) -> UITargetedPreview? {
        contextMenuTargetedPreview()
    }

    public func contextMenuInteraction(
        _ interaction: UIContextMenuInteraction,
        willDisplayMenuFor configuration: UIContextMenuConfiguration,
        animator: UIContextMenuInteractionAnimating?
    ) {
        PPUniversalHaptics.medium()
        store.isContextFocused = true
        guard !UIAccessibility.isReduceMotionEnabled else {
            return
        }
        animator?.addAnimations { [weak self] in
            self?.contentView.transform = CGAffineTransform(scaleX: 1.018, y: 1.018)
        }
    }

    public func contextMenuInteraction(
        _ interaction: UIContextMenuInteraction,
        willEndFor configuration: UIContextMenuConfiguration,
        animator: UIContextMenuInteractionAnimating?
    ) {
        animator?.addAnimations { [weak self] in
            self?.contentView.transform = .identity
            self?.store.isContextFocused = false
        }
        animator?.addCompletion { [weak self] in
            self?.store.showsOwnerRow = false
        }
    }

    private func contextMenuTargetedPreview() -> UITargetedPreview {
        let parameters = UIPreviewParameters()
        parameters.backgroundColor = .clear
        parameters.visiblePath = UIBezierPath(
            roundedRect: contentView.bounds,
            cornerRadius: 18
        )
        return UITargetedPreview(
            view: contentView,
            parameters: parameters
        )
    }

    private func clearObservers() {
        observers.forEach {
            NotificationCenter.default.removeObserver($0)
        }
        observers.removeAll()
    }

    private func installObservers() {
        let center = NotificationCenter.default
        observers.append(
            center.addObserver(
                forName: Notification.Name("CartUpdated"),
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.store.refreshCartQuantity()
                }
            }
        )
        observers.append(
            center.addObserver(
                forName: UIApplication.didEnterBackgroundNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.store.stopMediaPlayback()
                }
            }
        )
        observers.append(
            center.addObserver(
                forName: Notification.Name("PPSaveForLaterUpdatedNotification"),
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.store.refreshSavedForLaterState()
                }
            }
        )
        for name in ["LanguageDidChangeNotification", "PPLanguageDidChangeNotification"] {
            observers.append(
                center.addObserver(
                    forName: Notification.Name(name),
                    object: nil,
                    queue: .main
                ) { [weak self] _ in
                    self?.refreshThemeAppearance()
                    self?.reconfigureIfNeeded()
                }
            )
        }
    }
}

struct PPUniversalMediaRoundedShape: InsettableShape {
    let topRadius: CGFloat
    let bottomRadius: CGFloat
    private var insetAmount: CGFloat

    init(topRadius: CGFloat, bottomRadius: CGFloat, insetAmount: CGFloat = 0) {
        self.topRadius = topRadius
        self.bottomRadius = bottomRadius
        self.insetAmount = insetAmount
    }

    func inset(by amount: CGFloat) -> PPUniversalMediaRoundedShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }

    func path(in rect: CGRect) -> Path {
        let insetRect = rect.insetBy(dx: insetAmount, dy: insetAmount)
        guard insetRect.width > 0, insetRect.height > 0 else {
            return Path()
        }

        let maximumRadius = min(insetRect.width, insetRect.height) * 0.5
        let top = min(max(0, topRadius - insetAmount), maximumRadius)
        let bottom = min(max(0, bottomRadius - insetAmount), maximumRadius)
        var path = Path()

        path.move(to: CGPoint(x: insetRect.minX + top, y: insetRect.minY))
        path.addArc(
            tangent1End: CGPoint(x: insetRect.maxX, y: insetRect.minY),
            tangent2End: CGPoint(x: insetRect.maxX, y: insetRect.maxY),
            radius: top
        )
        path.addArc(
            tangent1End: CGPoint(x: insetRect.maxX, y: insetRect.maxY),
            tangent2End: CGPoint(x: insetRect.minX, y: insetRect.maxY),
            radius: bottom
        )
        path.addArc(
            tangent1End: CGPoint(x: insetRect.minX, y: insetRect.maxY),
            tangent2End: CGPoint(x: insetRect.minX, y: insetRect.minY),
            radius: bottom
        )
        path.addArc(
            tangent1End: CGPoint(x: insetRect.minX, y: insetRect.minY),
            tangent2End: CGPoint(x: insetRect.maxX, y: insetRect.minY),
            radius: top
        )
        path.closeSubpath()
        return path
    }
}

struct PPUniversalTopRoundedShape: Shape {
    let radius: CGFloat

    init(radius: CGFloat) {
        self.radius = radius
    }

    func path(in rect: CGRect) -> Path {
        Path(
            UIBezierPath(
                roundedRect: rect,
                byRoundingCorners: [.topLeft, .topRight],
                cornerRadii: CGSize(width: radius, height: radius)
            ).cgPath
        )
    }
}

extension View {
    @ViewBuilder
    func hidden(_ shouldHide: Bool) -> some View {
        if shouldHide {
            self.hidden()
        } else {
            self
        }
    }
}
