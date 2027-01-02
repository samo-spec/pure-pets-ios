import CoreImage
import ImageIO
import Vision
import SwiftUI
import UIKit

/// Home-only geometry values. These intentionally compose existing Pure Pets
/// tokens instead of changing legacy UIKit or non-Home SwiftUI surfaces.
enum HomeVisualTokens {
    // Layout rhythm
    static let contentHorizontalMargin = PPSpace.screenMargin
    static let routineRowSpacing = PPSpace.base
    static let compactRowSpacing = PPSpace.sm
    static let mediaRowSpacing = PPSpace.md
    static let sectionVerticalSpacing = PPSpace.xxl
    /// Breeze spacing between the top command surface and the leading hero card.
    static let heroTopBreezeSpacing = PPSpace.md
    static let minimumTouchTarget: CGFloat = 44
    /// The shared Home marketplace shelf is compact and proportional.
    static let universalCardHeight: CGFloat = 276
    static let universalAdsCardHeight: CGFloat = 244

    // Shared surfaces
    static let cardCorner: CGFloat = 20
    // Shared semi-square geometry for Home destination quick actions only.
    static let quickActionCorner: CGFloat = PPCorner.medium
    static let quickActionIconCorner: CGFloat = PPCorner.small
    static let universalCardCorner = PPUniversalCardMetrics.cornerRadius
    static let compactCardCorner = PPCorner.small
    static let iconContainerSize: CGFloat = 44
    static let compactIconContainerSize: CGFloat = 36
    static let iconContainerCorner = PPCorner.small
    static let compactButtonVisualHeight: CGFloat = 44
    static let primaryActionVisualHeight: CGFloat = 50
    static let discoveryCardHeight: CGFloat = 112
    static let discoveryCardContentInset: CGFloat = PPSpace.md + PPSpace.xxs
    static let discoveryCardVerticalInset = PPSpace.sm + PPSpace.xxs
    static let destinationTileHeight: CGFloat = 56
    static let destinationTileSpacing = PPSpace.md
    static let destinationIconContainerSize: CGFloat = 36
    static let destinationTileCorner = cardCorner
    static let destinationTileContentInset = PPSpace.base

    // Home commerce cards retain a 44pt hit target while their circular
    // utility affordances read visually lighter within the media field.
    static let productUtilityVisualSize: CGFloat = 40
    static let productDiscountInset = PPSpace.sm
    static let productDiscountVisualScale: CGFloat = 0.92
    static let productTitleToPriceSpacing = PPSpace.xs + PPSpace.xxs
    static let productPriceRowSpacing = PPSpace.xs + PPSpace.xxs
    /// The Home cart surface is visually unified across all action states.
    static let universalCartActionVisualHeight: CGFloat = 38
    static let advertisementActionVisualHeight: CGFloat = 38
    static let primaryActionCorner: CGFloat = 10
    static let advertisementActionCorner = primaryActionCorner

    // Command surface
    static let commandIconWeight: Font.Weight = .semibold
    static let commandDividerOpacity: Double = 0.66
    static let commandPaleTintMultiplier: Double = 0.72

    // Hero decoration remains deliberately subordinate to the central mark.
    static let heroFlankOpacity: Double = 0.52
    static let heroSatelliteOpacity: Double = 0.80
    static let heroSatelliteScale: CGFloat = 0.82

    static let stickyChromeBackdropHeight: CGFloat = 124
    static let heroHeight: CGFloat = 258
    static let heroShadowRadius: CGFloat = 18
    static let heroShadowOffsetY: CGFloat = 10
    /// A touch below the full-capsule radius: the command surface keeps its pill
    /// identity while reading slightly more composed and less balloon-like.
    static let commandPillCorner: CGFloat = 20

    static func reducedPaleTintOpacity(_ base: Double) -> Double {
        base * commandPaleTintMultiplier
    }

    static func cardBorder(
        colorScheme: ColorScheme,
        contrast: ColorSchemeContrast
    ) -> Color {
        if contrast == .increased {
            return Color.ppTextPrimary.opacity(0.62)
        }
        // Card separation comes from the opaque surface; retain only a quiet tonal edge.
        return Color.ppSurfaceBorder.opacity(colorScheme == .dark ? 0.65 : 0.45)
    }

    static func cardBorderWidth(contrast: ColorSchemeContrast) -> CGFloat {
        contrast == .increased ? 1.5 : 0.5
    }
}

// Home-only optical edge. Never applied to the navigation bar or nested items.
private struct HomeSectionBorderAccentKey: EnvironmentKey {
    static let defaultValue: Color = .homeBrand
}

extension EnvironmentValues {
    var homeSectionBorderAccent: Color {
        get { self[HomeSectionBorderAccentKey.self] }
        set { self[HomeSectionBorderAccentKey.self] = newValue }
    }
}

struct HomeLiquidSectionBorder: View {
    let shape: RoundedRectangle
    @Environment(\.homeSectionBorderAccent) private var accent
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        Group {
            if contrast == .increased || reduceTransparency {
                shape.strokeBorder(
                    contrast == .increased ? Color.ppTextPrimary : accent.opacity(0.55),
                    lineWidth: contrast == .increased ? 1.5 : 0.75
                )
            } else {
                shape.strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: accent.opacity(scheme == .dark ? 0.22 : 0.185), location: 0),
                            .init(color: accent.opacity(0.075), location: 0.32),
                            .init(color: accent.opacity(0.0325), location: 0.58),
                            .init(color: accent.opacity(scheme == .dark ? 0.17 : 0.1375), location: 1)
                        ],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.75
                )
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Exact shelf geometry shared by products, food, services, ads and skeletons.
/// A visible next-card slice is deliberate at every width, including RTL.
enum HomeCarouselMetrics {
    static let inset = HomeVisualTokens.contentHorizontalMargin
    static let gap: CGFloat = 12
    static let peek: CGFloat = 24

    static func cardWidth(viewport: CGFloat, accessibility: Bool) -> CGFloat {
        let available = max(1, viewport - inset * 2)
        if accessibility { return min(320, max(1, available - gap - peek)) }
        // Keep phone shelves compact: 2 complete cards and a peek of the 3rd.
        let width = (available + gap) / 2.25
        return min(available, min(176, max(148, width)))
    }
}

/// One Home-owned optical treatment for species artwork across UIKit and
/// SwiftUI. Every image still uses aspect-fit; these profiles only normalize
/// the transparent canvas and baseline for known silhouette families. Unknown
/// server categories receive a conservative fallback instead of title-based
/// or localization-dependent guessing.
struct HomeSpeciesArtworkTreatment: Equatable {
    let scale: CGFloat
    let horizontalOffsetRatio: CGFloat
    let baselineOffsetRatio: CGFloat

    static func resolved(for categoryID: Int) -> Self {
        switch categoryID {
        case 1, 11: // Birds and falcons: broad winged silhouettes.
            return Self(
                scale: 1.02,
                horizontalOffsetRatio: 0,
                baselineOffsetRatio: 0.025
            )
        case 5: // Cat is the optical reference for Home artwork.
            return Self(
                scale: 0.98,
                horizontalOffsetRatio: 0,
                baselineOffsetRatio: 0.04
            )
        case 6: // Dog needs a modest lift in perceived visual weight.
            return Self(
                scale: 1.05,
                horizontalOffsetRatio: 0,
                baselineOffsetRatio: 0.035
            )
        case 3: // Horse art carries more intrinsic whitespace; enlarge and recenter it.
            return Self(
                scale: 1.14,
                horizontalOffsetRatio: 0,
                baselineOffsetRatio: 0.02
            )
        case 2, 4, 10: // Other tall/long-bodied grazing animals.
            return Self(
                scale: 0.90,
                horizontalOffsetRatio: 0,
                baselineOffsetRatio: 0.05
            )
        case 7: // Fish: wide, low silhouette.
            return Self(
                scale: 1.04,
                horizontalOffsetRatio: 0,
                baselineOffsetRatio: 0.03
            )
        default:
            return Self(
                scale: 0.96,
                horizontalOffsetRatio: 0,
                baselineOffsetRatio: 0.035
            )
        }
    }

    func frame(in canvas: CGRect) -> CGRect {
        let width = canvas.width * scale
        let height = canvas.height * scale
        return CGRect(
            x: canvas.midX - (width / 2)
                + (canvas.width * horizontalOffsetRatio),
            y: canvas.midY - (height / 2)
                + (canvas.height * baselineOffsetRatio),
            width: width,
            height: height
        ).integral
    }

    func offset(for side: CGFloat) -> CGSize {
        CGSize(
            width: side * horizontalOffsetRatio,
            height: side * baselineOffsetRatio
        )
    }
}

/// The only accent families used by Home navigation and supporting surfaces.
enum HomeSemanticTone {
    static let brand = Color.ppPrimary
    static let health = Color.ppCareAccent
    static let care = Color.ppAdoptionAccent
}

/// Home-scoped Beiruti typography that participates in Dynamic Type without
/// changing typography behavior on unrelated legacy surfaces.
enum HomeFont {
    static func title1() -> Font {
        .custom("Beiruti-Bold", size: 28, relativeTo: .title)
    }

    static func title2() -> Font {
        .custom("Beiruti-Medium", size: 23, relativeTo: .title2)
    }

    static func headline() -> Font {
        .custom("Beiruti-Bold", size: 17, relativeTo: .headline)
    }

    static func callout() -> Font {
        .custom("Beiruti-Regular", size: 16, relativeTo: .callout)
    }

    static func subheadline() -> Font {
        .custom("Beiruti-Regular", size: 15, relativeTo: .subheadline)
    }

    static func footnote() -> Font {
        .custom("Beiruti-Regular", size: 14, relativeTo: .footnote)
    }

    static func caption1() -> Font {
        .custom("Beiruti-Regular", size: 12, relativeTo: .caption)
    }

    static func caption2() -> Font {
        .custom("Beiruti-Regular", size: 11, relativeTo: .caption2)
    }

    static func bold(_ size: CGFloat) -> Font {
        .custom(
            "Beiruti-Bold",
            size: size,
            relativeTo: relativeStyle(for: size)
        )
    }

    static func semiBold(_ size: CGFloat) -> Font {
        .custom(
            "Beiruti-Bold",
            size: size,
            relativeTo: relativeStyle(for: size)
        )
    }

    static func semibold(_ size: CGFloat) -> Font {
        semiBold(size)
    }

    static func medium(_ size: CGFloat) -> Font {
        .custom(
            "Beiruti-Medium",
            size: size,
            relativeTo: relativeStyle(for: size)
        )
    }

    static func regular(_ size: CGFloat) -> Font {
        .custom(
            "Beiruti-Regular",
            size: size,
            relativeTo: relativeStyle(for: size)
        )
    }

    static func black(_ size: CGFloat) -> Font {
        .custom(
            "Beiruti-Black",
            size: size,
            relativeTo: relativeStyle(for: size)
        )
    }

    private static func relativeStyle(for size: CGFloat) -> Font.TextStyle {
        switch size {
        case ...11: return .caption2
        case ...12: return .caption
        case ...13: return .footnote
        case ...15: return .subheadline
        case ...17: return .body
        case ...20: return .title3
        default: return .title2
        }
    }
}

@available(iOS 15.0, *)
struct HomeCommandBar: View {
    let state: HomeViewState
    var searchProminence: PPHomeSearchProminence = .compact
    var customAccent: Color? = nil
    let searchAction: () -> Void
    let cartAction: () -> Void
    let locationAction: () -> Void
    let notificationsAction: () -> Void
    @ObservedObject var notificationBadge: HomeNotificationBadgeStore
    var novaAction: (() -> Void)?
    var searchDestinationAction: ((HomePriorityAction) -> Void)? = nil

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityShowButtonShapes) private var showButtonShapes
    @ScaledMetric(relativeTo: .body) private var searchHeight: CGFloat = 46

    static let controlSide: CGFloat = 44
    static var controlShape: Capsule { Capsule(style: .continuous) }

    private var stacksControls: Bool {
        typeSize >= .xxxLarge || searchProminence == .spotlight
    }

    var body: some View {
        Group {
            if stacksControls {
                VStack(alignment: .leading, spacing: PPSpace.xs) {
                    searchField
                    HStack(spacing: PPSpace.xs) {
                        notificationButton
                        Spacer(minLength: 0)
                        directoryMenu
                        novaButton
                        cartButton
                    }
                }
            } else {
                HStack(spacing: PPSpace.xxs) {
                    searchField
                    directoryMenu
                    notificationButton
                    novaButton
                    cartButton
                }
            }
        }
        .padding(.horizontal, HomeVisualTokens.contentHorizontalMargin)
        .padding(.vertical, PPSpace.xs)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.homeCanvas.ignoresSafeArea(edges: .top))
        .environment(\.layoutDirection, state.isRightToLeft ? .rightToLeft : .leftToRight)
    }

    private var searchField: some View {
        let shape = RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous)
        return Button(action: searchAction) {
            HStack(spacing: PPSpace.sm) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(customAccent ?? Color.ppAccentText)
                    .accessibilityHidden(true)
                Text(HomeModelAdapter.localized("home_universal_search_placeholder", fallback: "Search Pure Pets"))
                    .font(HomeFont.medium(16))
                    .foregroundStyle(Color.ppTextPrimary)
                    .underline(showButtonShapes)
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, PPSpace.md)
            .padding(.vertical, PPSpace.xs)
            .frame(maxWidth: .infinity, minHeight: min(searchHeight, 60), alignment: .leading)
            .background(Color.ppSurface, in: shape)
            .overlay {
                shape.strokeBorder(
                    HomeVisualTokens.cardBorder(colorScheme: colorScheme, contrast: contrast),
                    lineWidth: HomeVisualTokens.cardBorderWidth(contrast: contrast)
                )
                .allowsHitTesting(false)
            }
            .contentShape(shape)
        }
        .buttonStyle(HomeCardPressStyle())
        .accessibilityLabel(HomeModelAdapter.localized("home_pulse_search_a11y", fallback: "Search Pure Pets"))
        .accessibilityHint(HomeModelAdapter.localized("home_search_direct_hint", fallback: "Search products, pets and services"))
        .accessibilityIdentifier("home.search.open")
    }

    @ViewBuilder
    private var directoryMenu: some View {
        if let searchDestinationAction {
            Menu {
                Button(action: locationAction) {
                    Label(HomeModelAdapter.localized("home_pulse_location_context", fallback: "Your area"), systemImage: "location")
                }
                Divider()
                ForEach(state.priorityActions.filter { $0.destination != .petProfile }) { destination in
                    Button { searchDestinationAction(destination) } label: {
                        Label(destination.title, systemImage: destination.destination == .food ? "carrot" : destination.systemImage)
                    }
                }
            } label: {
                commandGlyph("square.grid.2x2")
            }
            .accessibilityLabel(HomeModelAdapter.localized("home_search_destinations", fallback: "Browse Pure Pets destinations"))
            .accessibilityIdentifier("home.search.destinations")
        }
    }

    private var notificationButton: some View {
        let hasUnread = state.isUserLoggedIn && notificationBadge.hasUnread
        return Button(action: notificationsAction) {
            commandGlyph("bell")
                .overlay(alignment: .topTrailing) {
                    if hasUnread {
                        Circle()
                            .fill(Color.ppPrimary)
                            .frame(width: 8, height: 8)
                            .padding(6)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
        }
        .buttonStyle(HomeCardPressStyle())
        .accessibilityLabel(HomeModelAdapter.localized("notifications_inbox_tab", fallback: "Notifications"))
        .accessibilityValue(hasUnread
            ? HomeModelAdapter.localized("home_notifications_unread", fallback: "Unread notifications")
            : "")
        .accessibilityIdentifier("home.notifications.open")
    }

    @ViewBuilder
    private var novaButton: some View {
        if !PPHomePresentationFlags.hidesNovaInCommandSurface, state.config.novaFloatingVisible, let novaAction {
            Button(action: novaAction) { HomeHeaderSparkleMotion() }
                .buttonStyle(HomeCardPressStyle())
                .accessibilityLabel(HomeModelAdapter.localized("nova_empty_title", fallback: "Ask Nova"))
                .accessibilityHint(HomeModelAdapter.localized("nova_empty_subtitle", fallback: "Smart shopping assistant from Pure Pets"))
        }
    }

    private var cartButton: some View {
        Button(action: cartAction) {
            commandGlyph("cart")
                .overlay(alignment: .topTrailing) {
                    if state.cartCount > 0 {
                        Text(verbatim: state.cartCount > 99
                            ? HomeModelAdapter.localized("storefront_cart_overflow", fallback: "99+")
                            : state.cartCount.formatted(.number.locale(Locale(identifier: state.languageCode))))
                            .font(.system(size: 10, weight: .bold).monospacedDigit())
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, PPSpace.xs)
                            .frame(minWidth: 18, minHeight: 18)
                            .background(customAccent ?? Color.ppPrimary, in: Capsule())
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
        }
        .buttonStyle(HomeCardPressStyle())
        .accessibilityLabel(HomeModelAdapter.localized("home_pulse_cart_a11y", fallback: "Cart"))
        .accessibilityValue(String(format: HomeModelAdapter.localized("home_pulse_cart_count_a11y", fallback: "%d items"), state.cartCount))
    }

    private func commandGlyph(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 18, weight: .medium))
            .foregroundStyle(Color.ppTextPrimary)
            .frame(width: Self.controlSide, height: Self.controlSide)
            .contentShape(Rectangle())
    }
}

struct HomeLocationContextButton: View {
    let state: HomeViewState
    let action: () -> Void

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Button(action: action) {
            HStack(spacing: PPSpace.sm) {
                Image(systemName: locationSymbol)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.ppPrimary)
                    .frame(width: 32, height: 32)
                    .background(Color.ppPrimary.opacity(0.10), in: Circle())
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 1) {
                    Text(
                        HomeModelAdapter.localized(
                            "home_pulse_location_label",
                            fallback: "Area"
                        )
                    )
                    .font(HomeFont.caption2())
                    .foregroundStyle(Color.ppTextSecondary)

                    Text(locationTitle)
                        .font(HomeFont.medium(14))
                        .foregroundStyle(Color.ppTextPrimary)
                        .lineLimit(2)
                }

                Image(systemName: "chevron.forward")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color.ppTextSecondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, PPSpace.sm)
            .padding(.vertical, PPSpace.xs)
            .frame(minHeight: 48)
            .background(
                Color.ppSurfaceRaised.opacity(contrast == .increased ? 1 : 0.82),
                in: Capsule()
            )
            .overlay {
                Capsule().stroke(
                    contrast == .increased
                        ? Color.ppTextPrimary.opacity(0.62)
                        : Color.ppBorder,
                    lineWidth: contrast == .increased ? 1.4 : 0.7
                )
            }
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            [
                HomeModelAdapter.localized(
                    "home_pulse_location_label",
                    fallback: "Area"
                ),
                locationTitle,
            ].joined(separator: ", ")
        )
        .environment(
            \.layoutDirection,
            state.isRightToLeft ? .rightToLeft : .leftToRight
        )
    }

    private var locationTitle: String {
        if !state.location.areaName.isEmpty {
            return state.location.areaName
        }
        switch state.location.presentation {
        case .loading:
            return HomeModelAdapter.localized(
                "home_pulse_location_loading",
                fallback: "Locating…"
            )
        case .denied, .restricted:
            return HomeModelAdapter.localized(
                "home_pulse_location_denied",
                fallback: "Choose manually"
            )
        case .failed:
            return HomeModelAdapter.localized(
                "home_pulse_location_failed",
                fallback: "Location unavailable"
            )
        case .notDetermined, .ready:
            return HomeModelAdapter.localized(
                "home_pulse_choose_area",
                fallback: "Choose area"
            )
        }
    }

    private var locationSymbol: String {
        switch state.location.presentation {
        case .loading: return "location.circle"
        case .denied, .restricted: return "location.slash.fill"
        case .failed: return "exclamationmark.triangle.fill"
        case .notDetermined, .ready:
            return state.location.isManual ? "mappin.circle.fill" : "location.fill"
        }
    }
}

@available(iOS 15.0, *)
struct HomeCompanionScopeLine: View {
    let detail: String
    let restoreTitle: String?
    let onRestore: () -> Void
    var reflowsInHero = false
    var scopeAccent: UIColor? = nil
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorSchemeContrast) private var contrast

    // Both hero chips share one optical height; the action retains its
    // separate 44pt minimum interactive area.
    private let heroChipHeight: CGFloat = 36

    var body: some View {
        if reflowsInHero {
            if let restoreTitle, !restoreTitle.isEmpty {
                if #available(iOS 16.0, *), typeSize < .xxLarge {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: PPSpace.md) {
                            scope.fixedSize()
                            Spacer(minLength: 0)
                            restore(restoreTitle).fixedSize()
                        }
                        multilineScope(restoreTitle)
                    }
                } else {
                    multilineScope(restoreTitle)
                }
            } else {
                scope.fixedSize(horizontal: false, vertical: true)
            }
        } else {
            compactScope
        }
    }

    private func multilineScope(_ title: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            scope
            restore(title)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var compactScope: some View {
        HStack(spacing: PPSpace.md) {
            scope
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 0)
            if let restoreTitle, !restoreTitle.isEmpty {
                restore(restoreTitle)
                    .transition(.opacity)
            }
        }
        // This scope row is informational when no restore action exists.
        // The restore button itself retains its 44pt hit target when present.
    }

    private var scopeInk: Color {
        guard contrast != .increased, let scopeAccent else { return Color.ppTextPrimary }
        let traits = UITraitCollection(userInterfaceStyle: scheme == .dark ? .dark : .light)
        return Color(uiColor: HomeHeroV2Palette.identityAccent(scopeAccent, traits: traits, on: UIColor.ppSecondarySurface))
    }

    private var scope: some View {
        Group {
            if reflowsInHero {
                HStack(spacing: PPSpace.xs) {
                    Image(systemName: "square.grid.2x2")
                        .font(.caption.weight(.semibold))
                        .accessibilityHidden(true)
                    Text(verbatim: detail)
                        .font(HomeFont.semiBold(15))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(scopeInk)
                .padding(.horizontal, PPSpace.sm)
                .padding(.vertical, PPSpace.xs)
                .frame(minHeight: heroChipHeight)
                // Keep the scope affordance typographic; the hero itself
                // provides the containing surface, so no extra chip fill.
                .frame(minHeight: HomeVisualTokens.minimumTouchTarget)
            } else {
                Text(verbatim: detail)
                    .font(HomeFont.medium(15))
                    .foregroundStyle(contrast == .increased ? Color.ppTextPrimary : Color.ppTextSecondary)
                    .lineLimit(1)
            }
        }
        .accessibilityIdentifier("home.hero.browsingScope")
    }

    private func restore(_ title: String) -> some View {
        Button(action: onRestore) {
            Label {
                Text(verbatim: title)
                    .font(HomeFont.semiBold(15))
                    .multilineTextAlignment(.leading)
                    .lineLimit(reflowsInHero ? nil : 1)
            } icon: {
                Image(systemName: "arrow.uturn.backward")
                    .font(.footnote.weight(.semibold))
            }
            .foregroundStyle(Color.ppAccentText)
            .padding(.horizontal, reflowsInHero ? PPSpace.sm : 0)
            .padding(.vertical, reflowsInHero ? PPSpace.xs : 0)
            .frame(minWidth: HomeVisualTokens.minimumTouchTarget,
                   minHeight: reflowsInHero ? heroChipHeight : HomeVisualTokens.minimumTouchTarget,
                   alignment: .leading)
            // No chip fill or outline: retain the action's typography,
            // spacing and full touch target directly on the hero surface.
            .frame(minHeight: HomeVisualTokens.minimumTouchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(HomeCardPressStyle())
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityIdentifier("home.hero.restorePetScope")
    }
}

enum HomeCompanionHeroStyle: Equatable {
    case standard, shopWindow, dohaWalk
}

/// Profile and context switching are distinct native controls. The real pet
/// portrait anchors the shared hero surface; category art remains discovery art.
@available(iOS 15.0, *)
struct HomeCompanionIdentity: View {
    let pets: [HomePetModel]
    let selectedPet: HomePetModel?
    var accent: UIColor = .ppPrimary
    var compact = false
    var showsIdentityTag = false
    var passportStyle = false
    var browsingDetail: String? = nil
    /// Layout tuning used only by the OFF hero; the original Living Companion
    /// presentation keeps the default geometry and behavior.
    var offHeroLayout = false
    var companionHeroStyle: HomeCompanionHeroStyle = .standard
    let onSelect: (HomePetModel) -> Void
    let onEdit: () -> Void
    let onOpenProfiles: () -> Void
    var isBrowsingAllCategories = false
    var onBrowseAllCategories: (() -> Void)? = nil

    @Environment(\.homeShelfViewportWidth) private var viewportWidth
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @ScaledMetric(relativeTo: .title) private var scaledPortraitSide: CGFloat = 68

    @ScaledMetric(relativeTo: .title) private var scaledCompactPortraitSide: CGFloat = 50

    private var portraitSide: CGFloat {
        if compact { return min(scaledCompactPortraitSide, 68) }
        if offHeroLayout { return min(scaledPortraitSide, 76) }
        return min(scaledPortraitSide, 84)
    }
    private var traits: UITraitCollection {
        UITraitCollection(userInterfaceStyle: scheme == .dark ? .dark : .light)
    }
    private var accentInk: Color {
        Color(uiColor: HomeHeroV2Palette.identityAccent(accent, traits: traits,
            on: UIColor(Color.homeSurface), increasedContrast: contrast == .increased))
    }

    private var isOffHeroCompact: Bool {
        offHeroLayout && compact
    }

    private var heroWidth: CGFloat {
        viewportWidth - 2 * HomeVisualTokens.contentHorizontalMargin
    }

    private var stacksProfile: Bool {
        let threshold: DynamicTypeSize = passportStyle || companionHeroStyle != .standard ? .xxLarge : .xxxLarge
        return typeSize >= threshold
    }

    var body: some View {
        VStack(alignment: .leading, spacing: offHeroLayout ? PPSpace.xxs : PPSpace.sm) {
            if let pet = selectedPet {
                if stacksProfile {
                    profileButton(pet)
                    switchMenu(pet)
                } else if companionHeroStyle != .standard {
                    HStack(spacing: heroWidth <= 355 ? PPSpace.sm : PPSpace.md) {
                        profileButton(pet)
                        switchMenu(pet)
                    }
                } else {
                    HStack(
                        alignment: .center,
                        spacing: isOffHeroCompact ? PPSpace.sm : (offHeroLayout ? PPSpace.md : PPSpace.sm)
                    ) {
                        profileButton(pet)
                        if isOffHeroCompact {
                            Rectangle()
                                .fill(Color.ppSurfaceBorder.opacity(contrast == .increased ? 1 : 0.85))
                                .frame(width: 1, height: 28)
                                .padding(.horizontal, PPSpace.xxs)
                                .accessibilityHidden(true)
                        }
                        switchMenu(pet)
                    }
                }
            } else {
                Button(action: onOpenProfiles) {
                    identity(pet: nil)
                }
                .buttonStyle(HomeCardPressStyle())
                .accessibilityIdentifier("home.hero.addPet")
                .accessibilityLabel(addTitle)
                .accessibilityHint(HomeModelAdapter.localized("home_companion_add_detail", fallback: "Their profile and everyday care, together"))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home.hero.petContext")
    }

    private var addTitle: String {
        HomeModelAdapter.localized("home_context_add_pet", fallback: "Add your companion")
    }

    private var nameSize: CGFloat {
        if compact { return 16 }
        if offHeroLayout { return selectedPet == nil ? 20 : 26 }
        if passportStyle { return selectedPet == nil ? 21 : 23 }
        if showsIdentityTag { return selectedPet == nil ? 22 : 25 }
        return selectedPet == nil ? 24 : 30
    }

    private func profileButton(_ pet: HomePetModel) -> some View {
        Button(action: onEdit) {
            switch companionHeroStyle {
            case .standard:
                identity(pet: pet)
            case .shopWindow:
                HomeShopWindowPortrait(pet: pet, side: heroWidth > 355 ? 64 : 56, accent: accentInk)
            case .dohaWalk:
                dohaPortrait(pet)
            }
        }
        .buttonStyle(HomeCardPressStyle())
        .accessibilityLabel(String(format: HomeModelAdapter.localized(
            "home_companion_open_profile_format", fallback: "Open %@’s profile"), displayName(pet)))
        .accessibilityValue(Text(verbatim: [pet.breedOrCategory, browsingDetail]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")))
        .accessibilityIdentifier("home.hero.openPetProfile")
    }

    private var heroAccent: Color {
        contrast == .increased ? Color.ppTextPrimary : Color.ppAccentText
    }

    private func dohaPortrait(_ pet: HomePetModel) -> some View {
        let tapSide: CGFloat = 56
        return HomeCompanionTag(
            pet: pet, accent: accentInk, showsAdd: false, compactPassport: true, heroSide: tapSide
        )
        .overlay {
            if contrast == .increased {
                Circle().strokeBorder(Color.ppTextPrimary, lineWidth: 2)
            } else {
                Circle().stroke(Color.white, lineWidth: 2)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            Image(systemName: "pencil")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(heroAccent)
                .frame(width: 22, height: 22)
                .background(Color.ppSurfaceElevated, in: Circle())
                .overlay {
                    Circle().strokeBorder(
                        contrast == .increased ? Color.ppTextPrimary : Color.ppSurfaceBorder,
                        lineWidth: contrast == .increased ? 1.5 : 0.5
                    )
                }
                .accessibilityHidden(true)
        }
        .frame(width: tapSide, height: tapSide)
        .contentShape(Rectangle())
    }

    private func heroSwitchLabel(_ pet: HomePetModel) -> some View {
        let shopWindow = companionHeroStyle == .shopWindow
        return VStack(alignment: .leading, spacing: 0) {
            Text(HomeModelAdapter.localized("home_living_welcome", fallback: "My companion"))
                .font(HomeFont.bold(14))
                .foregroundStyle(shopWindow ? heroAccent : Color.ppTextPrimary)
            HStack(spacing: PPSpace.sm) {
                Text(verbatim: displayName(pet))
                    .font(HomeFont.black(shopWindow ? 23 : 22))
                    .foregroundStyle(Color.ppTextPrimary)
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(heroAccent)
                    .fixedSize()
                    .accessibilityHidden(true)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(minWidth: HomeVisualTokens.minimumTouchTarget,
               minHeight: HomeVisualTokens.minimumTouchTarget, alignment: .leading)
        .contentShape(Rectangle())
    }

    @State private var showsCompanionSwitcher = false
    @State private var openProfilesAfterSwitcherDismissal = false

    // Keep the switcher intentionally compact: half the screen is the
    // presentation contract. Additional companions scroll inside the sheet;
    // the header and primary manage action remain anchored.
    private var compactCompanionSheetHeight: CGFloat {
        UIScreen.main.bounds.height * 0.50
    }

    private var passportSwitchSurface: UIColor {
        HomeHeroV2Palette.blend(
            HomeHeroV2Palette.sourceAccent(accent, traits: traits),
            with: UIColor.ppSurface.resolvedColor(with: traits),
            ratio: scheme == .dark ? 0.14 : 0.09
        )
    }

    private var passportInk: Color {
        Color(uiColor: HomeHeroV2Palette.profileInk(
            accent, traits: traits, switchSurface: passportSwitchSurface,
            increasedContrast: contrast == .increased
        ))
    }

    private func switchMenu(_ pet: HomePetModel) -> some View {
        Button {
            openProfilesAfterSwitcherDismissal = false
            UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.25)
            showsCompanionSwitcher = true
        } label: {
            let label = HomeModelAdapter.localized("home_companion_switch", fallback: "Switch")
            if companionHeroStyle != .standard {
                heroSwitchLabel(pet)
            } else if passportStyle {
                HStack(spacing: PPSpace.sm) {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.subheadline.weight(.medium))
                        .accessibilityHidden(true)
                    Text(verbatim: label).font(HomeFont.bold(16))
                }
                .foregroundStyle(passportInk)
                .padding(.horizontal, PPSpace.md)
                .padding(.vertical, PPSpace.sm)
                .frame(minHeight: 38)
                .background(Color(uiColor: passportSwitchSurface), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                .frame(minHeight: HomeVisualTokens.minimumTouchTarget)
                .contentShape(Rectangle())
            } else {
                HStack(spacing: PPSpace.xs) {
                    Text(verbatim: label)
                        .font(isOffHeroCompact ? HomeFont.bold(15) : HomeFont.medium(15))
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption.weight(isOffHeroCompact ? .bold : .semibold))
                }
                .foregroundStyle(accentInk)
                .padding(.horizontal, PPSpace.md)
                .frame(minWidth: HomeVisualTokens.minimumTouchTarget, minHeight: HomeVisualTokens.minimumTouchTarget)
                .background(Color.ppSurface, in: Capsule())
                .overlay {
                    if !showsIdentityTag {
                        Capsule().strokeBorder(HomeVisualTokens.cardBorder(colorScheme: scheme, contrast: contrast),
                                              lineWidth: HomeVisualTokens.cardBorderWidth(contrast: contrast))
                    }
                }
                .contentShape(Capsule())
            }
        }
        .buttonStyle(HomeCardPressStyle())
        .sheet(isPresented: $showsCompanionSwitcher, onDismiss: {
            guard openProfilesAfterSwitcherDismissal else { return }
            openProfilesAfterSwitcherDismissal = false
            onOpenProfiles()
        }) {
            if #available(iOS 16.4, *) {
                companionSwitcherSheet(pet)
                    .presentationDetents([.height(compactCompanionSheetHeight)])
                    .presentationDragIndicator(.visible)
                    .presentationBackground(
                        reduceTransparency
                            ? AnyShapeStyle(Color.ppSurface)
                            : AnyShapeStyle(.ultraThinMaterial)
                    )
                    .presentationCornerRadius(PPCorner.large)
                    .presentationContentInteraction(.scrolls)
            } else if #available(iOS 16.0, *) {
                companionSwitcherSheet(pet)
                    .presentationDetents([.height(compactCompanionSheetHeight)])
                    .presentationDragIndicator(.visible)
            } else {
                companionSwitcherSheet(pet)
                    .background(CompanionExpandedSheetConfiguration().frame(width: 0, height: 0))
            }
        }
        .fixedSize(horizontal: companionHeroStyle == .standard && !typeSize.isAccessibilitySize, vertical: true)
        .accessibilityLabel(HomeModelAdapter.localized("home_companion_switch_a11y", fallback: "Change Home’s companion"))
        .accessibilityValue(displayName(pet))
        .accessibilityIdentifier("home.hero.switchPet")
    }

    private func companionSwitcherSheet(_ pet: HomePetModel) -> some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            HStack(alignment: .center, spacing: PPSpace.sm) {
                PPSheetBackButton { showsCompanionSwitcher = false }
                    .accessibilityLabel(HomeModelAdapter.localized("Close", fallback: "Close"))
                    .accessibilityIdentifier("home.hero.switchPet.close")
                HStack(alignment: .center, spacing: PPSpace.sm) {
                    ZStack {
                        Circle().fill(Color.ppSoftRose.opacity(0.78))
                        Image(systemName: "pawprint.fill")
                            .font(.system(size: 21, weight: .semibold))
                            .foregroundStyle(Color.ppPrimary)
                    }
                    .frame(width: 38, height: 38)
                    .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: PPSpace.xs) {
                        Text(HomeModelAdapter.localized(
                            "home_companion_switch_a11y",
                            fallback: "Change Home’s companion"
                        ))
                        .font(HomeFont.bold(19))
                        .foregroundStyle(Color.ppTextPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)

                        Text(HomeModelAdapter.localized(
                            "home_companion_switch_subtitle",
                            fallback: "Choose the companion who shapes your Home experience."
                        ))
                        .font(HomeFont.regular(12))
                        .foregroundStyle(Color.ppTextSecondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            ScrollView(.vertical, showsIndicators: false) {
                companionSwitcherRows(pet)
                    .padding(.bottom, PPSpace.xs)
            }
            .frame(maxHeight: .infinity)
            .layoutPriority(1)

            Divider()
                .overlay(Color.ppSurfaceBorder.opacity(0.75))

            Button {
                // UIKit navigation waits until SwiftUI has fully dismissed this sheet.
                openProfilesAfterSwitcherDismissal = true
                showsCompanionSwitcher = false
            } label: {
                HStack(spacing: PPSpace.md) {
                    Image(systemName: "pawprint.fill")
                        .font(.system(size: 18, weight: .semibold))

                    Text(HomeModelAdapter.localized(
                        "home_companion_menu_manage_pets",
                        fallback: "Manage companions"
                    ))
                    .font(HomeFont.bold(16))

                    Spacer(minLength: PPSpace.sm)

                    Image(systemName: "chevron.forward")
                        .font(.system(size: 16, weight: .bold))
                        .flipsForRightToLeftLayoutDirection(true)
                }
                .foregroundStyle(Color.white)
                .padding(.horizontal, PPSpace.lg)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background {
                    RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous)
                        .fill(LinearGradient(
                            colors: [Color.ppPrimary, Color.ppPrimary.opacity(0.88)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ))
                }
                .contentShape(RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous))
            }
            .buttonStyle(HomeCardPressStyle())
            .accessibilityHint(HomeModelAdapter.localized(
                "home_companion_manage_pets_hint",
                fallback: "Open your companion profiles."
            ))
            .accessibilityIdentifier("home.hero.switchPet.manageCompanions")
        }
        .padding(.horizontal, PPSpace.base)
        .padding(.top, PPSpace.xl)
        .padding(.bottom, PPSpace.xs)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background {
            ZStack {
                if reduceTransparency {
                    Color.ppSurface
                } else {
                    Rectangle().fill(.ultraThinMaterial)
                    Color.ppSurface.opacity(scheme == .dark ? 0.18 : 0.28)
                }
            }
            .ignoresSafeArea()
        }
    }

    // iOS 15 has no SwiftUI detents; configure the owning UIKit sheet.
    private struct CompanionExpandedSheetConfiguration: UIViewControllerRepresentable {
        func makeUIViewController(context: Context) -> Controller { Controller() }
        func updateUIViewController(_ controller: Controller, context: Context) {
            controller.configureSheet()
        }

        final class Controller: UIViewController {
            override func loadView() {
                view = UIView()
                view.backgroundColor = .clear
                view.isUserInteractionEnabled = false
            }

            override func viewWillAppear(_ animated: Bool) {
                super.viewWillAppear(animated)
                configureSheet()
            }

            override func didMove(toParent parent: UIViewController?) {
                super.didMove(toParent: parent)
                configureSheet()
            }

            func configureSheet() {
                var owner = parent
                while let candidate = owner {
                    if let sheet = candidate.sheetPresentationController {
                        sheet.detents = [.medium()]
                        sheet.selectedDetentIdentifier = .medium
                        sheet.prefersGrabberVisible = true
                        sheet.prefersScrollingExpandsWhenScrolledToEdge = false
                        sheet.preferredCornerRadius = PPCorner.large
                        return
                    }
                    owner = candidate.parent
                }
            }
        }
    }

    private func companionSwitcherRows(_ pet: HomePetModel) -> some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            if let onBrowseAllCategories {
                Button {
                    showsCompanionSwitcher = false
                    onBrowseAllCategories()
                } label: {
                    switcherRow(
                        title: HomeModelAdapter.localized(
                            "home_companion_menu_all_categories",
                            fallback: "All categories"
                        ),
                        subtitle: HomeModelAdapter.localized(
                            "home_companion_all_scope_detail",
                            fallback: "Explore without a category filter"
                        ),
                        selected: isBrowsingAllCategories,
                        status: isBrowsingAllCategories
                            ? HomeModelAdapter.localized("home_companion_all_scope_active_badge", fallback: "Current browsing scope")
                            : nil,
                        isAllCategories: true
                    ) {
                        ZStack {
                            RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous)
                                .fill(Color.ppSoftRose.opacity(0.78))
                            Image(systemName: "square.grid.2x2")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(Color.ppPrimary)
                        }
                        .frame(width: 42, height: 42)
                    }
                }
                .buttonStyle(HomeCardPressStyle())
                .disabled(isBrowsingAllCategories)
                .accessibilityAddTraits(isBrowsingAllCategories ? .isSelected : [])
                .accessibilityIdentifier("home.hero.switchPet.browseAllCategories")

                Rectangle()
                    .fill(Color.ppSurfaceBorder.opacity(0.75))
                    .frame(height: 1)
                    .padding(.vertical, PPSpace.xxs)
                    .accessibilityHidden(true)
            }

            ForEach(pets) { candidate in
                let selected = candidate.id == pet.id
                Button {
                    showsCompanionSwitcher = false
                    onSelect(candidate)
                } label: {
                    switcherRow(
                        title: displayName(candidate),
                        subtitle: candidate.breedOrCategory,
                        selected: selected,
                        status: selected
                            ? HomeModelAdapter.localized("home_companion_active_badge", fallback: "Current Home companion")
                            : nil
                    ) {
                        ZStack {
                            RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous)
                                .fill(Color.ppSecondarySurface)
                            if let url = candidate.imageURL,
                               !url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                HomeRemoteImage(
                                    urlString: url,
                                    placeholder: UIImage(systemName: "pawprint.fill"),
                                    contentMode: .scaleAspectFill,
                                    cacheKey: candidate.id,
                                    displaySize: CGSize(width: 76, height: 76),
                                    symbolTint: Color.ppTextSecondary,
                                    placeholderBackground: Color.ppSecondarySurface,
                                    showsRetryAction: false
                                )
                            } else {
                                Image(systemName: "pawprint.fill")
                                    .font(.system(size: 27, weight: .medium))
                                    .foregroundStyle(Color.ppTextSecondary)
                            }
                        }
                        .frame(width: 76, height: 76)
                        .clipShape(RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous)
                                .strokeBorder(Color.ppSurface.opacity(0.9), lineWidth: 1.5)
                        }
                    }
                }
                .buttonStyle(HomeCardPressStyle())
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("home.hero.switchPet.pet.\(candidate.id)")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func switcherRow<Portrait: View>(
        title: String,
        subtitle: String,
        selected: Bool,
        status: String? = nil,
        isAllCategories: Bool = false,
        @ViewBuilder portrait: () -> Portrait
    ) -> some View {
        let shape = RoundedRectangle(
            cornerRadius: isAllCategories ? PPCorner.medium : PPCorner.card,
            style: .continuous
        )

        return HStack(spacing: PPSpace.sm) {
            portrait()
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: PPSpace.xxs) {
                Text(verbatim: title)
                    .font(HomeFont.bold(16))
                    .foregroundStyle(Color.ppTextPrimary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)

                Text(verbatim: subtitle)
                    .font(HomeFont.regular(12))
                    .foregroundStyle(Color.ppTextSecondary)
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let status, !typeSize.isAccessibilitySize {
                Text(verbatim: status)
                    .font(HomeFont.medium(12))
                    .foregroundStyle(selected ? Color.ppPrimary : Color.ppTextSecondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, PPSpace.sm)
                    .padding(.vertical, PPSpace.xs)
                    .background(
                        selected ? Color.ppPrimary.opacity(0.10) : Color.ppSecondarySurface,
                        in: Capsule()
                    )
                    .fixedSize(horizontal: false, vertical: true)
            }

            ZStack {
                Circle()
                    .fill(selected ? Color.ppPrimary : Color.ppTextSecondary.opacity(0.10))
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Color.white)
                } else {
                    Circle()
                        .fill(Color.ppTextSecondary.opacity(0.36))
                        .frame(width: 6, height: 6)
                }
            }
            .frame(width: 27, height: 27)
            .accessibilityHidden(true)
        }
        .padding(.horizontal, PPSpace.sm)
        .padding(.vertical, PPSpace.xs)
        .frame(minHeight: isAllCategories ? 64 : 84)
        .background {
            // No stroked row outline: the soft semantic surface carries selection.
            shape.fill(selected ? Color.ppPrimary.opacity(scheme == .dark ? 0.20 : 0.085)
                                : Color.ppSurface.opacity(scheme == .dark ? 0.32 : 0.50))
        }
        .contentShape(shape)
        .accessibilityElement(children: .combine)
    }

    private func identity(pet: HomePetModel?) -> some View {
        HStack(
            alignment: .center,
            spacing: isOffHeroCompact ? PPSpace.md : (offHeroLayout ? PPSpace.lg : PPSpace.md)
        ) {
            if showsIdentityTag {
                HomeCompanionTag(pet: pet, accent: accentInk, showsAdd: pet == nil)
            } else {
                let shape = RoundedRectangle(cornerRadius: compact ? PPCorner.medium : PPCorner.card, style: .continuous)
                ZStack {
                    shape.fill(Color.ppSurface)
                    if let pet, let url = pet.imageURL, !url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        HomeRemoteImage(urlString: url,
                                        placeholder: isOffHeroCompact ? nil : UIImage(systemName: "pawprint.fill"),
                                        contentMode: .scaleAspectFill, cacheKey: pet.id,
                                        displaySize: CGSize(width: portraitSide, height: portraitSide),
                                        symbolTint: accentInk,
                                        placeholderBackground: Color.ppSurface,
                                        showsRetryAction: false)
                    } else {
                        Image(systemName: pet == nil ? "plus" : "pawprint.fill")
                            .font(.title2.weight(.medium))
                            .foregroundStyle(accentInk)
                    }
                }
                .frame(width: portraitSide, height: portraitSide)
                .clipShape(shape)
                .overlay { shape.strokeBorder(HomeVisualTokens.cardBorder(colorScheme: scheme, contrast: contrast),
                                              lineWidth: HomeVisualTokens.cardBorderWidth(contrast: contrast)) }
                .accessibilityHidden(true)
            }

            VStack(alignment: .leading, spacing: isOffHeroCompact ? PPSpace.xxs : 0) {
                if pet != nil && !compact && !showsIdentityTag {
                    Text(HomeModelAdapter.localized("home_launcher_companions_hero_eyebrow", fallback: "Your companion"))
                        .font(HomeFont.medium(14))
                        .foregroundStyle(Color.ppTextSecondary)
                }
                Text(verbatim: pet.map(displayName) ?? addTitle)
                    .font(HomeFont.bold(isOffHeroCompact && pet == nil ? 15 : nameSize))
                    .foregroundStyle(Color.ppTextPrimary)
                    .lineLimit(isOffHeroCompact && !typeSize.isAccessibilitySize ? 1 : nil)
                if let browsingDetail, passportStyle {
                    Text(verbatim: browsingDetail)
                        .font(HomeFont.medium(15))
                        .foregroundStyle(passportInk)
                } else if let pet {
                    let species = pet.breedOrCategory.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !species.isEmpty {
                        Text(verbatim: HomeModelAdapter.isolated(species))
                            .font(isOffHeroCompact
                                ? HomeFont.medium(13)
                                : (showsIdentityTag ? HomeFont.medium(15) : HomeFont.subheadline()))
                            .foregroundStyle(passportStyle ? passportInk : accentInk)
                            .lineLimit(isOffHeroCompact && !typeSize.isAccessibilitySize ? 1 : nil)
                    }
                } else if !compact || isOffHeroCompact {
                    Text(HomeModelAdapter.localized("home_companion_add_detail", fallback: "Their profile and everyday care, together"))
                        .font(isOffHeroCompact ? HomeFont.regular(13) : HomeFont.subheadline())
                        .foregroundStyle(Color.ppTextSecondary)
                        .lineLimit(isOffHeroCompact && !typeSize.isAccessibilitySize ? 2 : nil)
                }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)

            if isOffHeroCompact && pet == nil {
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.ppTextSecondary)
                    .accessibilityHidden(true)
            }
        }
        .frame(minHeight: isOffHeroCompact ? HomeVisualTokens.minimumTouchTarget : nil)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
    }

    private func displayName(_ pet: HomePetModel) -> String {
        let name = pet.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return HomeModelAdapter.isolated(name.isEmpty ? HomeModelAdapter.localized("pet_name_placeholder", fallback: "Pet name") : name)
    }
}

/// The shop window frames the selected pet independently of the active browsing filter.
@available(iOS 15.0, *)
private struct HomeShopWindowPortrait: View {
    let pet: HomePetModel
    let side: CGFloat
    let accent: Color

    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    // The collar and pencil share a 128-unit design space centered on the photo.
    private static let roundCollar = Path(ellipseIn: CGRect(x: -61, y: -61, width: 122, height: 122))
    private static let catCollar = Path { path in
        path.move(to: CGPoint(x: -53, y: -30))
        path.addQuadCurve(to: CGPoint(x: -52, y: -65), control: CGPoint(x: -57, y: -43))
        path.addQuadCurve(to: CGPoint(x: -45, y: -68), control: CGPoint(x: -51, y: -70))
        path.addQuadCurve(to: CGPoint(x: -20, y: -56), control: CGPoint(x: -33, y: -65))
        path.addQuadCurve(to: CGPoint(x: 20, y: -56), control: CGPoint(x: 0, y: -63))
        path.addQuadCurve(to: CGPoint(x: 45, y: -68), control: CGPoint(x: 33, y: -65))
        path.addQuadCurve(to: CGPoint(x: 52, y: -65), control: CGPoint(x: 51, y: -70))
        path.addQuadCurve(to: CGPoint(x: 53, y: -30), control: CGPoint(x: 57, y: -43))
        path.addArc(center: .zero, radius: 61, startAngle: .degrees(-30), endAngle: .degrees(210), clockwise: false)
        path.closeSubpath()
    }
    private static let innerEars = Path { path in
        for sign: CGFloat in [-1, 1] {
            path.move(to: CGPoint(x: sign * 48, y: -43))
            path.addQuadCurve(to: CGPoint(x: sign * 46, y: -60), control: CGPoint(x: sign * 49, y: -50))
            path.addQuadCurve(to: CGPoint(x: sign * 29, y: -53), control: CGPoint(x: sign * 41, y: -59))
            path.addQuadCurve(to: CGPoint(x: sign * 48, y: -37), control: CGPoint(x: sign * 40, y: -48))
            path.closeSubpath()
        }
    }

    private var rose: LinearGradient {
        LinearGradient(
            colors: contrast == .increased
                ? [Color(hex: 0xB51748), Color(hex: 0x931037)]
                : [Color(hex: 0xF04D72), Color(hex: 0xD52856), Color(hex: 0xB51748)],
            startPoint: UnitPoint(x: 0.32, y: 0.03), endPoint: UnitPoint(x: 0.68, y: 0.97)
        )
    }

    var body: some View {
        let unit = side / 128
        let isCat = HomeHeroPetArt(rawValue: pet.categoryID) == .cat
        let transform = CGAffineTransform(translationX: side / 2, y: side / 2).scaledBy(x: unit, y: unit)
        let collar = (isCat ? Self.catCollar : Self.roundCollar).applying(transform)
        HomeCompanionTag(
            pet: pet, accent: contrast == .increased ? Color.ppTextPrimary : accent,
            showsAdd: false, compactPassport: true, heroSide: side - PPSpace.md
        )
        .frame(width: side, height: side)
        .background {
            collar.fill(rose)
                .shadow(color: Color(hex: 0x9C2141).opacity(reduceTransparency ? 0 : 0.17), radius: 1, y: 0.85)
            if isCat {
                Self.innerEars.applying(transform).fill(Color(hex: 0xF4A0AC))
            }
            if contrast == .increased {
                collar.stroke(Color.ppTextPrimary, lineWidth: 1.5)
            }
            Circle().fill(Color.ppSurface).padding(PPSpace.xs)
        }
        .overlay(alignment: .bottomTrailing) {
            Image(systemName: "pencil")
                .font(.system(size: 26 * unit, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 44 * unit, height: 44 * unit)
                .background(rose, in: Circle())
                .overlay {
                    if !reduceTransparency && contrast != .increased {
                        Circle().strokeBorder(Color.white.opacity(0.22), lineWidth: 0.7)
                    }
                }
                .padding(2 * unit)
                .background(Color.ppSurfaceElevated, in: Circle())
                .padding(2 * unit)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
    }
}

/// A collar tag identifies the profile without implying ownership of the account's order.
@available(iOS 15.0, *)
struct HomeCompanionTag: View {
    let pet: HomePetModel?
    let accent: Color
    let showsAdd: Bool
    var compactPassport = false
    var heroSide: CGFloat? = nil
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let side: CGFloat = heroSide ?? (compactPassport || typeSize.isAccessibilitySize ? 48 : 64)
        ZStack(alignment: .bottomTrailing) {
            ZStack {
                Circle().fill(Color.ppSoftRose)
                if let pet, let url = pet.imageURL, !url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    HomeRemoteImage(
                        urlString: url,
                        placeholder: UIImage(systemName: "pawprint.fill"),
                        contentMode: .scaleAspectFill,
                        cacheKey: pet.id,
                        displaySize: CGSize(width: side, height: side),
                        symbolTint: accent,
                        placeholderBackground: Color.ppSoftRose,
                        showsRetryAction: false
                    )
                } else {
                    Image(systemName: "pawprint.fill")
                        .font(.system(size: side * 0.42, weight: .medium))
                        .foregroundStyle(accent)
                }
            }
            .frame(width: compactPassport ? side : side - 8, height: compactPassport ? side : side - 8)
            .clipShape(Circle())
            .frame(width: side, height: side)
            .background(Color.ppSurface, in: Circle())
            .overlay {
                if !compactPassport { Circle().strokeBorder(accent, lineWidth: 1.5) }
            }
            .background(alignment: .top) {
                if !compactPassport {
                    Circle().strokeBorder(accent, lineWidth: 1.5)
                        .frame(width: 10, height: 10)
                        .offset(y: -5)
                }
            }

            if showsAdd {
                Image(systemName: "plus")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 22, height: 22)
                    .background(Color.ppPrimary, in: Circle())
                    .overlay { Circle().strokeBorder(Color.ppSurface, lineWidth: 1.5) }
            }
        }
        .padding(.top, compactPassport ? 0 : 5)
        .accessibilityHidden(true)
    }
}

struct HomePetSwitcher: View {
    let pets: [HomePetModel]
    let selectedID: String?
    let onSelect: (HomePetModel) -> Void
    let onEdit: () -> Void
    var contextSubtitle: String? = nil
    var restoreContextTitle: String? = nil
    var onRestoreContext: (() -> Void)? = nil

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(
            alignment: .leading,
            spacing: PPHomeSectionHeaderMetrics.contentSpacing
        ) {
            PPHomeSectionHeading(
                title: HomeModelAdapter.localized(
                    "home_pulse_pet_context_title",
                    fallback: "Your pet context"
                ),
                subtitle: contextSubtitle ?? HomeModelAdapter.localized(
                    "home_pulse_pet_context_subtitle",
                    fallback: "Home priorities follow the selected pet"
                ),
                actionTitle: restoreContextTitle ?? HomeModelAdapter.localized(
                    "Edit",
                    fallback: "Edit"
                ),
                action: restoreContextTitle == nil ? onEdit : onRestoreContext
            )
            .padding(.horizontal, HomeVisualTokens.contentHorizontalMargin)

            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: PPSpace.sm) {
                    ForEach(pets) { pet in
                        HomePetIdentityPill(
                            pet: pet,
                            selected: pet.id == selectedID,
                            action: { activate(pet) }
                        )
                    }
                }
                .padding(.horizontal, HomeVisualTokens.contentHorizontalMargin)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .center, spacing: PPSpace.sm) {
                        ForEach(Array(pets.enumerated()), id: \.element.id) { index, pet in
                            HomePetIdentityPill(
                                pet: pet,
                                selected: pet.id == selectedID,
                                action: { activate(pet) }
                            )
                            .modifier(HomePetPillCascade(ordinal: index))
                        }
                    }
                    .padding(.horizontal, HomeVisualTokens.contentHorizontalMargin)
                    .padding(.top, PPSpace.xs)
                    .padding(.bottom, PPSpace.sm)
                }
                .contentMarginsCompat()
                .scrollShadowClipDisabledCompat()
            }
        }
    }

    private func activate(_ pet: HomePetModel) {
        if pet.id == selectedID {
            onEdit()
        } else {
            onSelect(pet)
        }
    }
}

private struct HomePetIdentityPill: View {
    let pet: HomePetModel
    let selected: Bool
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @FocusState private var isFocused: Bool

    private let shape = RoundedRectangle(
        cornerRadius: PPCorner.medium,
        style: .continuous
    )

    private var expanded: Bool { dynamicTypeSize.isAccessibilitySize }
    private var lift: CGFloat { PPSpace.md }
    private var stageHeight: CGFloat { expanded ? 120 : compactWidth * 0.50 }
    private var showDefaultBelow: Bool { pet.isDefault && dynamicTypeSize >= .xxLarge }

    private var tint: Color {
        if selected { return .ppPrimary }
        switch HomeHeroPetArt(rawValue: pet.categoryID) {
        case .bird, .falcon, .turtle: return .ppSuccess
        case .cat, .camel, .hamster: return .ppWarning
        default: return .ppInfo
        }
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 0) {
                portrait
                copyStack
                    .padding(.horizontal, PPSpace.sm)
                    .padding(.bottom, PPSpace.sm)
            }
            .frame(width: expanded ? nil : compactWidth)
            .frame(maxWidth: expanded ? .infinity : nil)
            .background {
                // Only clip the backdrop. The portrait has its own headroom
                // inside the button and the horizontal scroll viewport.
                Color.ppSurfaceElevated
                    .overlay(alignment: .top) { stage }
                    .clipShape(shape)
                    .overlay {
                        shape.strokeBorder(
                            isFocused ? Color.ppPrimary : borderColor,
                            lineWidth: isFocused ? 3 : borderWidth
                        )
                    }
                    .padding(.top, lift)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(HomePetIdentityPressStyle())
        .focused($isFocused)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint(accessibilityHint)
        .accessibilityIdentifier("home.pet.\(pet.id)")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .animation(selectionAnimation, value: selected)
    }

    private var stage: some View {
        GeometryReader { proxy in
            let diameter = min(proxy.size.width * 0.90, stageHeight * 1.8)
            ZStack(alignment: .top) {
                if selected {
                    Color.ppSoftRose
                } else {
                    tint.opacity(0.11)
                }
                Circle()
                    .fill(tint.opacity(0.09))
                    .frame(width: diameter, height: diameter)
                    .offset(y: PPSpace.sm)
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
            .clipped()
        }
        .frame(height: stageHeight)
    }

    private var portrait: some View {
        AppFeedImageScope { scope in
            let binding = "\(scope.utf8.count):\(scope)\(normalizedImageURL ?? "")"
            return HomePetProfilePortrait(
                url: normalizedImageURL,
                scope: scope,
                binding: binding,
                art: HomeHeroPetArt(rawValue: pet.categoryID),
                height: stageHeight + lift
            )
            .id(binding)
        }
        .frame(maxWidth: .infinity)
        .frame(height: stageHeight + lift, alignment: .bottom)
        .overlay(alignment: .bottom) {
            HomePetCaptionCurve()
                .fill(Color.ppSurfaceElevated)
                .frame(height: PPSpace.md)
                .padding(.horizontal, borderWidth)
        }
        .overlay(alignment: .top) {
            HStack(alignment: .center, spacing: 0) {
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundStyle(Color.ppAccentText)
                        .frame(width: PPSpace.lg, height: PPSpace.lg)
                        .background(Color.ppSurfaceElevated, in: Circle())
                }
                Spacer(minLength: 0)
                if pet.isDefault && !showDefaultBelow {
                    defaultStatus
                        .padding(.horizontal, PPSpace.xs)
                        .padding(.vertical, PPSpace.xxs)
                        .background(Color.ppSurfaceElevated.opacity(0.94), in: Capsule())
                }
            }
            .padding(.horizontal, PPSpace.sm)
            .padding(.top, lift + PPSpace.sm)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var copyStack: some View {
        VStack(spacing: PPSpace.xxs) {
            Text(displayName)
                .font(HomeFont.headline())
                .foregroundStyle(Color.ppTextPrimary)
                .lineLimit(expanded ? nil : 2)
                .minimumScaleFactor(0.9)

            if let petContext {
                Text(petContext)
                    .font(HomeFont.caption1())
                    .foregroundStyle(Color.ppTextSecondary)
                    .lineLimit(expanded ? nil : 2)
                    .minimumScaleFactor(0.88)
            }

            if showDefaultBelow { defaultStatus }
            selectionStatus.padding(.top, PPSpace.xs)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var selectionStatus: some View {
        HStack(spacing: PPSpace.xs) {
            Text(
                selected
                    ? HomeModelAdapter.localized(
                        "home_pet_profile_open_cta",
                        fallback: "Open pet profile"
                    )
                    : HomeModelAdapter.localized(
                        "home_pulse_pet_choose_status",
                        fallback: "Show on Home"
                    )
            )
            .font(HomeFont.bold(13))
            .lineLimit(expanded ? nil : 2)
            .minimumScaleFactor(0.9)

            Image(systemName: "chevron.forward")
                .font(.system(size: 9, weight: .bold))
        }
        .foregroundStyle(
            selected
                ? (contrast == .increased ? Color.ppTextPrimary : Color.ppAccentText)
                : Color.ppTextSecondary
        )
    }

    private var defaultStatus: some View {
        HStack(spacing: PPSpace.xxs) {
            Image(systemName: "star.fill")
                .font(.system(size: 9, weight: .semibold))
            Text(HomeModelAdapter.localized("Default", fallback: "Default"))
                .font(HomeFont.bold(11))
                .lineLimit(showDefaultBelow ? nil : 1)
        }
        .foregroundStyle(contrast == .increased ? Color.ppTextPrimary : Color.ppAccentText)
    }

    private var displayName: String {
        let name = pet.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            return HomeModelAdapter.localized(
                "pet_name_placeholder",
                fallback: "Pet name"
            )
        }
        return name
    }

    private var petContext: String? {
        let context = [pet.breedOrCategory, pet.age]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " • ")
        return context.isEmpty ? nil : context
    }

    private var normalizedImageURL: String? {
        let imageURL = pet.imageURL?.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        guard let imageURL, !imageURL.isEmpty else { return nil }
        return imageURL
    }

    private var accessibilityLabel: String {
        let statuses = [
            selected
                ? HomeModelAdapter.localized(
                    "home_pulse_pet_selected_status",
                    fallback: "Selected"
                )
                : nil,
            pet.isDefault
                ? HomeModelAdapter.localized("Default", fallback: "Default")
                : nil,
        ]
        .compactMap { $0 }

        return ([displayName, petContext].compactMap { $0 } + statuses)
            .joined(separator: ", ")
    }

    private var accessibilityHint: String {
        selected
            ? HomeModelAdapter.localized(
                "home_pet_profile_open_hint",
                fallback: "Opens the pet profile editor"
            )
            : HomeModelAdapter.localized(
                "home_pulse_pet_context_subtitle",
                fallback: "Choose which pet context to view"
            )
    }

    private var borderColor: Color {
        if contrast == .increased {
            return selected ? Color.ppPrimary : Color.ppTextPrimary
        }
        return selected
            ? Color.ppPrimary.opacity(0.16)
            : Color.ppSurfaceBorder.opacity(0.45)
    }

    private var borderWidth: CGFloat {
        contrast == .increased ? 1.5 : 0.5
    }

    private var compactWidth: CGFloat {
        dynamicTypeSize >= .xxLarge || horizontalSizeClass == .regular ? 210 : 162
    }

    private var selectionAnimation: Animation? {
        reduceMotion
            ? nil
            : .spring(
                response: 0.36,
                dampingFraction: 0.88,
                blendDuration: 0.08
            )
    }
}

/// The shallow white edge covers the base of the portrait without masking its ears.
private struct HomePetCaptionCurve: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.maxY),
            control: CGPoint(x: rect.midX, y: rect.minY - rect.height * 0.5)
        )
        path.closeSubpath()
        return path
    }
}

private struct HomePetProfilePortrait: View {
    let url: String?
    let scope: String
    let binding: String
    let art: HomeHeroPetArt?
    let height: CGFloat

    private final class PortraitPhoto: ObservableObject {
        @Published var image: UIImage?
        init(url: String?, scope: String) {
            guard let url, AppRemoteImagePipeline.bindingScope == scope else { return }
            image = AppRemoteImagePipeline.cachedThumbnail(
                urlString: url, displaySize: CGSize(width: 240, height: 240)
            )
        }
    }

    @StateObject private var loaded: PortraitPhoto
    @State private var download: AppRemoteImageTask?
    @State private var cutout: UIImage?
    private var photo: UIImage? { loaded.image }

    init(url: String?, scope: String, binding: String, art: HomeHeroPetArt?, height: CGFloat) {
        self.url = url
        self.scope = scope
        self.binding = binding
        self.art = art
        self.height = height
        _loaded = StateObject(wrappedValue: PortraitPhoto(url: url, scope: scope))
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            if let cutout {
                subject(cutout)
            } else if let photo {
                // Keep the original photo usable on older systems, during
                // processing, and whenever the foreground is ambiguous.
                let side = height - PPSpace.md
                Image(uiImage: photo)
                    .resizable()
                    .scaledToFill()
                    .frame(width: side, height: side)
                    .clipShape(Circle())
                    .overlay { Circle().strokeBorder(Color.ppSurfaceElevated, lineWidth: 2) }
            } else if let art, let fallback = UIImage(named: art.fallbackAsset) {
                subject(fallback)
            } else {
                Image(systemName: "pawprint.fill")
                    .font(.system(size: height * 0.33, weight: .medium))
                    .foregroundStyle(Color.ppTextSecondary)
                    .frame(height: height - PPSpace.md)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .onAppear {
            guard let url, photo == nil, download == nil else { return }
            download = AppRemoteImagePipeline.load(
                urlString: url,
                displaySize: CGSize(width: 240, height: 240)
            ) { image in
                download = nil
                guard AppRemoteImagePipeline.bindingScope == scope, let image else { return }
                loaded.image = image
            }
        }
        .onDisappear {
            download?.cancel()
            download = nil
        }
        .task(id: photo.map { ObjectIdentifier($0) }) {
            guard #available(iOS 17.0, *), let photo, cutout == nil else { return }
            let result = await HomePetCutouts.shared.subject(in: photo, key: binding)
            guard !Task.isCancelled, AppRemoteImagePipeline.bindingScope == scope else { return }
            cutout = result
        }
    }

    private func subject(_ image: UIImage) -> some View {
        Image(uiImage: image)
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .shadow(color: Color.black.opacity(0.08), radius: 5, x: 0, y: 2)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .padding(.horizontal, PPSpace.md)
    }
}

/// Serialize Vision work away from the main actor. Only downsampled, scoped
/// images enter this cache. No derived photo is written to disk or uploaded.
@available(iOS 17.0, *)
private actor HomePetCutouts {
    static let shared = HomePetCutouts()

    // The first shared access can come from the portrait's main-actor task.
    // Initialize Core Image only when this actor has a valid crop to render.
    private lazy var context = CIContext(options: [.cacheIntermediates: false])
    private let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 20
        cache.totalCostLimit = 8 * 1024 * 1024
        return cache
    }()

    func subject(in image: UIImage, key: String) -> UIImage? {
        guard !Task.isCancelled else { return nil }
        if let cached = cache.object(forKey: key as NSString) { return cached }
        guard let source = image.cgImage else { return nil }
        let cgOrientation = orientation(of: image)
        let handler = VNImageRequestHandler(
            cgImage: source,
            orientation: cgOrientation,
            options: [:]
        )
        let request = VNGenerateForegroundInstanceMaskRequest()
        do {
            try handler.perform([request])
            guard !Task.isCancelled, let observation = request.results?.first,
                  observation.allInstances.count == 1 else { return nil }

            let maskBuffer = try observation.generateScaledMaskForImage(
                forInstances: observation.allInstances,
                from: handler
            )
            let orientedSource = CIImage(cgImage: source).oriented(cgOrientation)
            let alignedSource = orientedSource.transformed(
                by: CGAffineTransform(
                    translationX: -orientedSource.extent.origin.x,
                    y: -orientedSource.extent.origin.y
                )
            )
            let extent = alignedSource.extent
            guard !Task.isCancelled, min(extent.width, extent.height) >= 32 else { return nil }

            var rawMask = CIImage(cvPixelBuffer: maskBuffer)
            if rawMask.extent != extent {
                let scaleX = extent.width / max(rawMask.extent.width, 1)
                let scaleY = extent.height / max(rawMask.extent.height, 1)
                rawMask = rawMask.transformed(
                    by: CGAffineTransform(
                        translationX: -rawMask.extent.origin.x,
                        y: -rawMask.extent.origin.y
                    ).scaledBy(x: scaleX, y: scaleY)
                )
            }

            let pixelScale = max(1.0, min(extent.width, extent.height) / 360.0)
            let erodeRadius = max(1.0, 1.4 * pixelScale)
            let featherRadius = max(0.8, 1.1 * pixelScale)
            let interiorErodeRadius = erodeRadius * 2.4
            let bleedRadius = max(3.5, 4.5 * pixelScale)

            // Trim the outermost dark-matte halo from Vision's raw mask, then
            // feather and tighten low-alpha residue for a clean fur silhouette.
            let refinedMask = rawMask
                .clampedToExtent()
                .applyingFilter("CIMorphologyMinimum", parameters: [
                    kCIInputRadiusKey: erodeRadius
                ])
                .applyingFilter("CIGaussianBlur", parameters: [
                    kCIInputRadiusKey: featherRadius
                ])
                .applyingFilter("CIColorMatrix", parameters: [
                    "inputRVector": CIVector(x: 1.39, y: 0, z: 0, w: 0),
                    "inputGVector": CIVector(x: 0, y: 1.39, z: 0, w: 0),
                    "inputBVector": CIVector(x: 0, y: 0, z: 1.39, w: 0),
                    "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
                    "inputBiasVector": CIVector(x: -0.194, y: -0.194, z: -0.194, w: 0),
                ])
                .applyingFilter("CIColorClamp", parameters: [
                    "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 0),
                    "inputMaxComponents": CIVector(x: 1, y: 1, z: 1, w: 1),
                ])
                .cropped(to: extent)

            // Bleed clean interior subject colors outward onto the semi-transparent
            // boundary so white/light fur never carries a dark background fringe.
            let interiorMask = rawMask
                .clampedToExtent()
                .applyingFilter("CIMorphologyMinimum", parameters: [
                    kCIInputRadiusKey: interiorErodeRadius
                ])
                .applyingFilter("CIGaussianBlur", parameters: [
                    kCIInputRadiusKey: featherRadius * 1.5
                ])
                .cropped(to: extent)

            let cleanInterior = alignedSource
                .applyingFilter("CIBlendWithMask", parameters: [
                    kCIInputBackgroundImageKey: CIImage.empty(),
                    kCIInputMaskImageKey: interiorMask,
                ])
                .cropped(to: extent)

            let edgeBleed = cleanInterior
                .clampedToExtent()
                .applyingFilter("CIGaussianBlur", parameters: [
                    kCIInputRadiusKey: bleedRadius
                ])
                .cropped(to: extent)
                .unpremultiplyingAlpha()

            let decontaminatedSource = alignedSource
                .applyingFilter("CIBlendWithMask", parameters: [
                    kCIInputBackgroundImageKey: edgeBleed,
                    kCIInputMaskImageKey: interiorMask,
                ])
                .cropped(to: extent)

            let cropRect = subjectBounds(
                in: maskBuffer,
                targetExtent: extent,
                padding: ceil(featherRadius + 2)
            )
            guard !Task.isCancelled, min(cropRect.width, cropRect.height) >= 32 else { return nil }

            let foreground = decontaminatedSource
                .applyingFilter("CIBlendWithMask", parameters: [
                    kCIInputBackgroundImageKey: CIImage.empty(),
                    kCIInputMaskImageKey: refinedMask,
                ])
                .cropped(to: cropRect)

            guard !Task.isCancelled,
                  let rendered = context.createCGImage(foreground, from: cropRect) else { return nil }
            let subject = UIImage(cgImage: rendered, scale: image.scale, orientation: .up)
            cache.setObject(subject, forKey: key as NSString, cost: rendered.bytesPerRow * rendered.height)
            return subject
        } catch {
            return nil
        }
    }

    private func subjectBounds(
        in maskBuffer: CVPixelBuffer,
        targetExtent: CGRect,
        padding: CGFloat
    ) -> CGRect {
        guard CVPixelBufferGetPixelFormatType(maskBuffer) == kCVPixelFormatType_OneComponent32Float else {
            return targetExtent
        }
        CVPixelBufferLockBaseAddress(maskBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(maskBuffer, .readOnly) }

        guard let base = CVPixelBufferGetBaseAddress(maskBuffer) else { return targetExtent }
        let width = CVPixelBufferGetWidth(maskBuffer)
        let height = CVPixelBufferGetHeight(maskBuffer)
        let floatsPerRow = CVPixelBufferGetBytesPerRow(maskBuffer) / MemoryLayout<Float>.size
        guard width > 0, height > 0, floatsPerRow >= width else { return targetExtent }

        let pixels = base.assumingMemoryBound(to: Float.self)
        var minX = width
        var minY = height
        var maxX = -1
        var maxY = -1
        let step = max(1, min(width, height) / 256)

        var y = 0
        while y < height {
            let row = pixels + (y * floatsPerRow)
            var x = 0
            while x < width {
                if row[x] > 0.20 {
                    if x < minX { minX = x }
                    if x > maxX { maxX = x }
                    if y < minY { minY = y }
                    if y > maxY { maxY = y }
                }
                x += step
            }
            y += step
        }

        guard maxX >= minX, maxY >= minY else { return targetExtent }

        // CVPixelBuffer has top-left origin; Core Image has bottom-left origin.
        let scaleX = targetExtent.width / CGFloat(width)
        let scaleY = targetExtent.height / CGFloat(height)
        let left = CGFloat(minX) * scaleX - padding
        let right = CGFloat(min(width, maxX + step)) * scaleX + padding
        let bottom = CGFloat(max(0, height - (maxY + step))) * scaleY - padding
        let top = CGFloat(height - minY) * scaleY + padding

        return CGRect(
            x: left,
            y: bottom,
            width: max(0, right - left),
            height: max(0, top - bottom)
        ).intersection(targetExtent).integral
    }

    private func orientation(of image: UIImage) -> CGImagePropertyOrientation {
        switch image.imageOrientation {
        case .up: return .up
        case .down: return .down
        case .left: return .left
        case .right: return .right
        case .upMirrored: return .upMirrored
        case .downMirrored: return .downMirrored
        case .leftMirrored: return .leftMirrored
        case .rightMirrored: return .rightMirrored
        @unknown default: return .up
        }
    }
}

private struct HomePetIdentityPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(
                isEnabled
                    ? (configuration.isPressed ? 0.86 : 1)
                    : 0.52
            )
            .scaleEffect(
                reduceMotion || !isEnabled
                    ? 1
                    : (configuration.isPressed ? 0.982 : 1)
            )
            .animation(
                reduceMotion
                    ? .easeOut(duration: 0.08)
                    : .easeOut(
                        duration: configuration.isPressed ? 0.08 : 0.16
                    ),
                value: configuration.isPressed
            )
    }
}

struct HomeMyPetProfileCard: View {
    let pets: [HomePetModel]
    let selectedID: String?
    let isLoading: Bool
    let errorMessage: String?
    let action: () -> Void

    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var isFocused: Bool

    var body: some View {
        Button(action: action) {
            cardBody
        }
        .buttonStyle(HomeMyPetProfileCardPressStyle())
        .disabled(isLoading)
        .focused($isFocused)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint(accessibilityHint)
        .accessibilityAddTraits(.isButton)
    }

    private var cardBody: some View {
        ZStack {
            HomeHeroField(
                accent: surfaceAccent,
                increasedContrast: contrast == .increased,
                cornerGlowOpacityScale: 0.72
            )

            contentLayer
                .padding(PPSpace.lg)
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: cardMinHeight)
        .clipShape(cardShape)
        .overlay {
            HomeHeroBorder(
                accent: surfaceAccent,
                darkMode: colorScheme == .dark,
                increasedContrast: contrast == .increased
            )
        }
        .contentShape(cardShape)
        .shadow(
            color: PPShadow.card.color,
            radius: colorScheme == .dark ? 0 : PPShadow.card.radius,
            x: PPShadow.card.x,
            y: colorScheme == .dark ? 0 : PPShadow.card.y
        )
        .overlay {
            if isFocused {
                cardShape.strokeBorder(
                    Color.ppPrimary,
                    lineWidth: contrast == .increased ? 3 : 2.4
                )
            }
        }
    }

    private var decorativeLayer: some View {
        Image("pawprint")
            .font(.system(size: 86, weight: .black))
            .foregroundStyle(
                Color.ppPrimary.opacity(
                    colorScheme == .dark ? 0.03 : 0.04
                )
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity,
                   alignment: .bottomTrailing)
            .padding(.trailing, -PPSpace.sm)
            .padding(.bottom, -PPSpace.sm)
            .accessibilityHidden(true)
    }

    private var contentLayer: some View {
        VStack(alignment: .leading, spacing: 0) {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: PPSpace.md) {
                    avatar
                    copyStack
                }
            } else {
                HStack(alignment: .top, spacing: PPSpace.lg) {
                    avatar
                    copyStack
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            Spacer(
                minLength: dynamicTypeSize.isAccessibilitySize
                    ? PPSpace.md : PPSpace.base
            )

            metaRow

            ctaView
                .padding(.top, PPSpace.md)
        }
    }

    private var copyStack: some View {
        VStack(alignment: .leading, spacing: PPSpace.xs) {
            eyebrowChip

            Text(title)
                .font(HomeFont.bold(24))
                .foregroundStyle(Color.ppTextPrimary)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                .minimumScaleFactor(0.84)
                .allowsTightening(true)
                .frame(minHeight: 30, alignment: .leading)
                .padding(.top, PPSpace.sm)

            Text(subtitle)
                .font(HomeFont.medium(13))
                .foregroundStyle(Color.ppTextSecondary)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 4 : 2)
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var eyebrowChip: some View {
        HStack(spacing: PPSpace.xxs) {
            Image(systemName: eyebrowSymbol)
                .font(.system(size: 9, weight: .bold))

            Text(eyebrow)
                .font(HomeFont.bold(11))
        }
        .foregroundStyle(Color.ppPrimary)
        .lineLimit(1)
        .minimumScaleFactor(0.84)
        .padding(.horizontal, PPSpace.md)
        .padding(.vertical, 4)
        .frame(minHeight: 24)
        .background(
            Color.ppPrimary.opacity(
                colorScheme == .dark ? 0.18 : 0.12
            ),
            in: Capsule()
        )
    }

    private var avatar: some View {
        ZStack {
            Circle()
                .fill(
                    Color.ppPrimary.opacity(
                        colorScheme == .dark ? 0.16 : 0.10
                    )
                )
                .overlay {
                    Circle().strokeBorder(borderColor, lineWidth: 1)
                }

            avatarContent
                .frame(width: 64, height: 64)
                .background(
                    Color.ppSurfaceRaised.opacity(
                        colorScheme == .dark ? 0.10 : 0.70
                    ),
                    in: Circle()
                )
                .clipShape(Circle())
                .overlay {
                    Circle().strokeBorder(
                        Color.white.opacity(
                            colorScheme == .dark ? 0.10 : 0.55
                        ),
                        lineWidth: 1.5
                    )
                }
        }
        .frame(width: 84, height: 84)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var avatarContent: some View {
        if let pet = defaultPet,
           let imageURL = pet.imageURL,
           !imageURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            HomeRemoteImage(
                urlString: imageURL,
                placeholder: UIImage(systemName: "pawprint.fill"),
                contentMode: .scaleAspectFill,
                cacheKey: pet.id,
                displaySize: CGSize(width: 68, height: 68),
                symbolTint: Color.ppPrimary,
                placeholderBackground: Color.ppSoftRose,
                showsRetryAction: false
            )
        } else if let pet = defaultPet {
            HomeGeneratedPetAvatar(
                name: petDisplayName(pet),
                accent: Color.ppPrimary
            )
        } else {
            Group {
                if UIImage(named: avatarSymbol) != nil {
                    Image(avatarSymbol)
                        .resizable()
                        .scaledToFit()
                } else {
                    Image(systemName: avatarSymbol)
                        .font(.system(size: 30, weight: .semibold))
                }
            }
            .foregroundStyle(Color.ppPrimary.opacity(0.86))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var metaRow: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: PPSpace.sm) {
                    metaChip(metaPrimary, symbol: metaPrimarySymbol, emphasized: true)
                    metaChip(metaSecondary, symbol: metaSecondarySymbol, emphasized: false)
                }
            } else {
                HStack(spacing: PPSpace.sm) {
                    metaChip(metaPrimary, symbol: metaPrimarySymbol, emphasized: true)
                    metaChip(metaSecondary, symbol: metaSecondarySymbol, emphasized: false)
                }
            }
        }
    }

    private func metaChip(
        _ text: String,
        symbol: String,
        emphasized: Bool
    ) -> some View {
        HStack(spacing: PPSpace.xs) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .semibold))

            Text(text)
                .font(HomeFont.medium(11))
        }
        .foregroundStyle(
            emphasized ? Color.ppTextPrimary : Color.ppTextSecondary
        )
        .lineLimit(1)
        .minimumScaleFactor(0.82)
        .padding(.horizontal, PPSpace.sm)
        .padding(.vertical, 6)
        .background(
            Color.ppSecondarySurface.opacity(
                colorScheme == .dark ? 0.50 : 0.70
            ),
            in: Capsule()
        )
    }

    private var ctaView: some View {
        HStack(spacing: PPSpace.sm) {
            Text(ctaTitle)
                .font(HomeFont.bold(13))
                .foregroundStyle(Color.ppPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.82)

            Spacer(minLength: PPSpace.sm)

            Image(systemName: forwardSymbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Color.ppPrimary)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, PPSpace.md)
        .frame(
            maxWidth: .infinity,
            minHeight: dynamicTypeSize.isAccessibilitySize ? 52 : 44,
            alignment: .center
        )
        .background(
            Color.ppPrimary.opacity(colorScheme == .dark ? 0.16 : 0.10),
            in: RoundedRectangle(cornerRadius: PPCorner.small + 4, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: PPCorner.small + 4, style: .continuous)
                .strokeBorder(
                    Color.ppPrimary.opacity(colorScheme == .dark ? 0.22 : 0.16),
                    lineWidth: 1
                )
        }
    }

    private var defaultPet: HomePetModel? {
        pets.first(where: { $0.isDefault })
    }

    private var hasProfilesWithoutDefault: Bool {
        !pets.isEmpty && defaultPet == nil
    }

    private var selectedPet: HomePetModel? {
        if let selectedID,
           let pet = pets.first(where: { $0.id == selectedID }) {
            return pet
        }
        return pets.first
    }

    private var eyebrow: String {
        if isLoading {
            return HomeModelAdapter.localized(
                "home_pulse_loading_title",
                fallback: "Loading"
            )
        }

        if errorMessage != nil {
            return HomeModelAdapter.localized(
                "pet_profiles_title",
                fallback: "Pet Profiles"
            )
        }

        if let pet = defaultPet, pet.isDefault {
            return HomeModelAdapter.localized(
                "pet_default_action",
                fallback: "Default pet"
            )
        }

        return HomeModelAdapter.localized(
            "pet_profiles_title",
            fallback: "Pet Profiles"
        )
    }

    private var title: String {
        if isLoading {
            return HomeModelAdapter.localized(
                "pet_profiles_title",
                fallback: "Pet Profiles"
            )
        }

        if errorMessage != nil {
            return HomeModelAdapter.localized(
                "pet_profiles_error_title",
                fallback: "Couldn't load pet profiles"
            )
        }

        if let pet = defaultPet {
            return petDisplayName(pet)
        }

        if hasProfilesWithoutDefault {
            return HomeModelAdapter.localized(
                "home_pet_profile_choose_default_title",
                fallback: "Choose your default pet"
            )
        }

        return HomeModelAdapter.localized(
            "home_pet_profile_empty_title",
            fallback: "Create your pet profile"
        )
    }

    private var subtitle: String {
        if isLoading {
            return HomeModelAdapter.localized(
                "pet_profiles_loading_home_subtitle",
                fallback: "Syncing your companion card and care details for the home feed."
            )
        }

        if let errorMessage {
            return errorMessage.trimmingCharacters(in: .whitespacesAndNewlines)
                .isEmpty
                ? HomeModelAdapter.localized(
                    "pet_profiles_error_subtitle",
                    fallback: "Check your connection and try again."
                )
                : errorMessage
        }

        if let pet = defaultPet {
            let headline = petSummary(for: pet)
            let detail = HomeModelAdapter.localized(
                "home_pet_profile_vaccine_prompt",
                fallback: "Open the profile to update vaccines, notes, and reminders."
            )
            return "\(headline)\n\(detail)"
        }

        if hasProfilesWithoutDefault {
            return HomeModelAdapter.localized(
                "home_pet_profile_choose_default_subtitle",
                fallback: "Pin one companion here for quick home access to care details, vaccines, and reminders."
            )
        }

        return HomeModelAdapter.localized(
            "home_pet_profile_empty_subtitle",
            fallback: "Turn this card into a pet dashboard with breed, vaccines, reminders, and your default companion."
        )
    }

    private var metaPrimary: String {
        if isLoading {
            return HomeModelAdapter.localized(
                "home_pet_profile_meta_syncing",
                fallback: "Live sync"
            )
        }

        if errorMessage != nil {
            return HomeModelAdapter.localized(
                "pet_profiles_refresh_accessibility",
                fallback: "Refresh pet profiles"
            )
        }

        if defaultPet != nil {
            return HomeModelAdapter.localized(
                "home_pet_profile_meta_vaccines",
                fallback: "Vaccines"
            )
        }

        if hasProfilesWithoutDefault {
            return savedProfilesText
        }

        return HomeModelAdapter.localized(
            "home_pet_profile_meta_vaccines",
            fallback: "Vaccines"
        )
    }

    private var metaSecondary: String {
        if isLoading {
            return HomeModelAdapter.localized(
                "home_pet_profile_meta_health",
                fallback: "Health details"
            )
        }

        if errorMessage != nil {
            return HomeModelAdapter.localized(
                "pet_profiles_title",
                fallback: "Pet Profiles"
            )
        }

        if defaultPet != nil {
            return savedProfilesText
        }

        if hasProfilesWithoutDefault {
            return HomeModelAdapter.localized(
                "home_pet_profile_set_default_meta",
                fallback: "Tap to set default"
            )
        }

        return HomeModelAdapter.localized(
            "home_pet_profile_meta_reminders",
            fallback: "Reminders"
        )
    }

    private var ctaTitle: String {
        if isLoading {
            return HomeModelAdapter.localized(
                "home_pulse_loading_title",
                fallback: "Please wait"
            )
        }

        if errorMessage != nil {
            return HomeModelAdapter.localized(
                "Retry",
                fallback: "Retry"
            )
        }

        if defaultPet != nil {
            return HomeModelAdapter.localized(
                "home_pet_profile_open_cta",
                fallback: "Open pet profile"
            )
        }

        if hasProfilesWithoutDefault {
            return HomeModelAdapter.localized(
                "home_pet_profile_open_editor_cta",
                fallback: "Open pet editor"
            )
        }

        return HomeModelAdapter.localized(
            "pet_profiles_add_first",
            fallback: "Add your first pet"
        )
    }

    private var savedProfilesText: String {
        let nounKey = pets.count == 1 ? "pet_profile_single" : "pet_profiles_title"
        let nounFallback = pets.count == 1 ? "profile" : "Pet Profiles"
        return "\(pets.count) \(HomeModelAdapter.localized(nounKey, fallback: nounFallback))"
    }

    private func petDisplayName(_ pet: HomePetModel) -> String {
        let name = pet.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            return HomeModelAdapter.localized(
                "pet_name_placeholder",
                fallback: "Pet name"
            )
        }
        return name
    }

    private func petSummary(for pet: HomePetModel) -> String {
        let parts = [
            pet.breedOrCategory.trimmingCharacters(in: .whitespacesAndNewlines),
            pet.age.trimmingCharacters(in: .whitespacesAndNewlines),
        ].filter { !$0.isEmpty }

        guard !parts.isEmpty else {
            return HomeModelAdapter.localized(
                "pet_profiles_home_ready",
                fallback: "Care details ready on home"
            )
        }

        return parts.joined(separator: " · ")
    }

    private var avatarSymbol: String {
        if isLoading {
            return "hourglass.circle.fill"
        }
        if errorMessage != nil {
            return "exclamationmark.triangle.fill"
        }
        if hasProfilesWithoutDefault {
            return "pawprint"
        }
        return "sparkles"
    }
    //Image("pawprint")
    private var forwardSymbol: String {
        layoutDirection == .rightToLeft ? "arrow.left" : "arrow.right"
    }

    private var cardMinHeight: CGFloat {
        if dynamicTypeSize.isAccessibilitySize {
            return 312
        }
        return horizontalSizeClass == .regular ? 248 : 232
    }

    private var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: PPCorner.hero, style: .continuous)
    }

    private var surfaceAccent: Color {
        if errorMessage != nil {
            return Color.ppError
        }
        return Color.homeBrand
    }

    private var borderColor: Color {
        contrast == .increased
            ? Color.ppTextPrimary.opacity(0.45)
            : Color.ppBorder.opacity(0.10)
    }

    private var eyebrowSymbol: String {
        if isLoading { return "arrow.triangle.2.circlepath" }
        if errorMessage != nil { return "exclamationmark.triangle.fill" }
        if defaultPet?.isDefault == true { return "star.fill" }
        return "pawprint.fill"
    }

    private var metaPrimarySymbol: String {
        if isLoading { return "arrow.triangle.2.circlepath" }
        if errorMessage != nil { return "arrow.clockwise" }
        if defaultPet != nil { return "syringe.fill" }
        if hasProfilesWithoutDefault { return "pawprint.fill" }
        return "syringe.fill"
    }

    private var metaSecondarySymbol: String {
        if isLoading { return "heart.text.square.fill" }
        if errorMessage != nil { return "exclamationmark.triangle.fill" }
        if defaultPet != nil { return "pawprint.fill" }
        if hasProfilesWithoutDefault { return "hand.tap.fill" }
        return "bell.badge.fill"
    }

    private var accessibilityLabel: String {
        [title, subtitle, metaPrimary, metaSecondary]
            .filter { !$0.isEmpty }
            .joined(separator: ". ")
    }

    private var accessibilityHint: String {
        if isLoading {
            return HomeModelAdapter.localized(
                "pet_profiles_loading_home_subtitle",
                fallback: "Syncing your companion card and care details for the home feed."
            )
        }

        if defaultPet != nil || hasProfilesWithoutDefault {
            return HomeModelAdapter.localized(
                "home_pet_profile_open_hint",
                fallback: "Opens the pet profile editor"
            )
        }

        return HomeModelAdapter.localized(
            "home_pet_profile_create_hint",
            fallback: "Opens pet profiles so you can add your first pet"
        )
    }
}

private struct HomeGeneratedPetAvatar: View {
    let name: String
    let accent: Color

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    accent.opacity(0.18),
                    Color.white.opacity(0.28),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Text(initial)
                .font(HomeFont.bold(26))
                .foregroundStyle(accent.opacity(0.86))
                .minimumScaleFactor(0.6)
                .accessibilityHidden(true)
        }
    }

    private var initial: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first else { return "P" }
        return String(first).uppercased()
    }
}

private struct HomeMyPetProfileCardPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(
                isEnabled
                    ? (configuration.isPressed ? 0.88 : 1)
                    : 0.62
            )
            .scaleEffect(
                reduceMotion || !isEnabled
                    ? 1
                    : (configuration.isPressed ? 0.986 : 1)
            )
            .animation(
                reduceMotion
                    ? .easeOut(duration: 0.08)
                    : .spring(
                        response: configuration.isPressed ? 0.18 : 0.28,
                        dampingFraction: 0.88
                    ),
                value: configuration.isPressed
            )
    }
}

private enum HomeQuickActionTone {
    static let lightSurfaceOpacity = 0.075
    static let darkSurfaceOpacity = 0.15

    static func accent(for action: HomePriorityAction) -> Color {
        switch action.id {
        case "shop", "ads":
            return HomeSemanticTone.brand
        case "pharmacy", "vet":
            return HomeSemanticTone.health
        case "food", "pet", "services", "adopt":
            return HomeSemanticTone.care
        default:
            return HomeSemanticTone.brand
        }
    }
}

struct HomePriorityGrid: View {
    let actions: [HomePriorityAction]
    let featuredPet: HomePetModel?
    var mainKindAccent: Color = .homeBrand
    let onSelect: (HomePriorityAction) -> Void

    @State private var selectedDomain: PPEcosystemDomain = .provisionsAndCare
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var petAction: HomePriorityAction? {
        actions.first(where: { $0.id == "pet" })
    }

    private var secondaryActions: [HomePriorityAction] {
        actions.filter { $0.id != "pet" }
    }

    var body: some View {
        if horizontalSizeClass == .regular {
            PPHomeIPadEcosystemWorkstation(
                petAction: petAction,
                featuredPet: featuredPet,
                actions: secondaryActions,
                onSelect: onSelect
            )
        } else {
            VStack(spacing: PPSpace.md) {
                PPEcosystemDomainSwitcher(
                    selectedDomain: $selectedDomain,
                    reduceMotion: reduceMotion,
                    mainKindAccent: mainKindAccent
                )

                switch selectedDomain {
                case .provisionsAndCare:
                    PPProvisionsCareArchitectureView(
                        actions: secondaryActions,
                        onSelect: onSelect
                    )
                case .liveCompanions:
                    PPLiveCompanionsArchitectureView(
                        petAction: petAction,
                        featuredPet: featuredPet,
                        actions: secondaryActions,
                        onSelect: onSelect
                    )
                }
            }
        }
    }
}

struct HomeFeaturedCardShape: Shape {
    var cornerRadius: CGFloat = PPCorner.medium
    var topTrailingDelta: CGFloat = 12
    var isRightToLeft: Bool = false

    func path(in rect: CGRect) -> Path {
        let base = cornerRadius
        let topTrailingRadius = cornerRadius + topTrailingDelta

        let tl = isRightToLeft ? topTrailingRadius : base
        let tr = isRightToLeft ? base : topTrailingRadius
        let bl = base
        let br = base

        if #available(iOS 16.0, *) {
            return UnevenRoundedRectangle(
                cornerRadii: RectangleCornerRadii(
                    topLeading: tl,
                    bottomLeading: bl,
                    bottomTrailing: br,
                    topTrailing: tr
                ),
                style: .continuous
            )
            .path(in: rect)
        } else {
            let minX = rect.minX
            let minY = rect.minY
            let maxX = rect.maxX
            let maxY = rect.maxY

            var path = Path()
            path.move(to: CGPoint(x: minX + tl, y: minY))
            path.addLine(to: CGPoint(x: maxX - tr, y: minY))
            if tr > 0 {
                path.addArc(
                    center: CGPoint(x: maxX - tr, y: minY + tr),
                    radius: tr,
                    startAngle: .degrees(-90),
                    endAngle: .degrees(0),
                    clockwise: false
                )
            }
            path.addLine(to: CGPoint(x: maxX, y: maxY - br))
            if br > 0 {
                path.addArc(
                    center: CGPoint(x: maxX - br, y: maxY - br),
                    radius: br,
                    startAngle: .degrees(0),
                    endAngle: .degrees(90),
                    clockwise: false
                )
            }
            path.addLine(to: CGPoint(x: minX + bl, y: maxY))
            if bl > 0 {
                path.addArc(
                    center: CGPoint(x: minX + bl, y: maxY - bl),
                    radius: bl,
                    startAngle: .degrees(90),
                    endAngle: .degrees(180),
                    clockwise: false
                )
            }
            path.addLine(to: CGPoint(x: minX, y: minY + tl))
            if tl > 0 {
                path.addArc(
                    center: CGPoint(x: minX + tl, y: minY + tl),
                    radius: tl,
                    startAngle: .degrees(180),
                    endAngle: .degrees(270),
                    clockwise: false
                )
            }
            path.closeSubpath()
            return path
        }
    }
}

struct HomeFeaturedPetCard: View {
    let action: HomePriorityAction
    let pet: HomePetModel?
    /// A fixed width preserves the legacy side-column geometry. `nil` lets the
    /// same card fill a phone-safe featured lane without compressing siblings.
    let regularWidth: CGFloat?
    let compactHeight: CGFloat
    let regularCircleSize: CGFloat
    let circleInset: CGFloat
    let onSelect: (HomePriorityAction) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.homeVerticalScrollActive) private var verticalScrollActive
    @State private var loadedPetImageIdentity: String?
    @State private var haloBreathing = false

    private var animationHaloSize: CGFloat {
        dynamicTypeSize.isAccessibilitySize ? 132 : regularCircleSize
    }

    private var animationViewSize: CGFloat {
        dynamicTypeSize.isAccessibilitySize
            ? 204
            : animationHaloSize * 1.55
    }

    private var subtitleColor: Color {
        Color.homeTextPrimary.opacity(
            contrast == .increased
                ? 0.92
                : (colorScheme == .dark ? 0.84 : 0.76)
        )
    }

    private var actionAccent: Color {
        HomeQuickActionTone.accent(for: action)
    }

    private var cardShape: HomeFeaturedCardShape {
        HomeFeaturedCardShape(
            cornerRadius: HomeVisualTokens.quickActionCorner,
            topTrailingDelta: 0,
            isRightToLeft: layoutDirection == .rightToLeft
        )
    }

    private var petImageURL: String? {
        let value = pet?.imageURL?.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        guard let value, !value.isEmpty else { return nil }
        return value
    }

    private var petImageIdentity: String? {
        guard let pet, let petImageURL else { return nil }
        return "\(pet.id)|\(petImageURL)"
    }

    /// The pet's own name when Home resolved one: real data, never invented.
    private var petName: String? {
        let name = pet?.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let name, !name.isEmpty else { return nil }
        return name
    }

    private func petEyebrow(_ name: String) -> some View {
        HStack(spacing: PPSpace.xxs) {
            Circle()
                .fill(actionAccent)
                .frame(width: 5, height: 5)
                .accessibilityHidden(true)

            Text(name)
                .font(HomeFont.bold(11))
                .foregroundStyle(Color.homeTextPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.80)
        }
        .padding(.horizontal, PPSpace.sm)
        .padding(.vertical, 3)
        .background(
            actionAccent.opacity(colorScheme == .dark ? 0.18 : 0.11),
            in: Capsule(style: .continuous)
        )
        .accessibilityHidden(true)
    }

    /// One action, one affordance. The retired gradient CTA duplicated the
    /// whole-card tap and shouted inside a quiet column; the manage row now
    /// states the destination in strong plain text while the card stays the
    /// single pressable surface.
    private var manageRow: some View {
        HStack(spacing: PPSpace.xs) {
            Text(
                HomeModelAdapter.localized(
                    "home_pulse_manage_pet_cta",
                    fallback: "إدارة حيواني"
                )
            )
            .font(HomeFont.bold(13))
            .foregroundStyle(Color.homeTextPrimary)
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
            .minimumScaleFactor(0.78)

            Image(systemName: "chevron.forward")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(actionAccent)
                .flipsForRightToLeftLayoutDirection(true)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: dynamicTypeSize.isAccessibilitySize ? 44 : 24)
    }

    var body: some View {
        Button {
            onSelect(action)
        } label: {
            VStack(spacing: 0) {
                animationArea
                    .padding(.top, circleInset)

                VStack(alignment: .leading, spacing: PPSpace.xxs) {
                    if let petName {
                        petEyebrow(petName)
                    }

                    Text(action.title)
                        .font(HomeFont.bold(17))
                        .foregroundStyle(Color.homeTextPrimary)
                        .multilineTextAlignment(.leading)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                        .minimumScaleFactor(0.80)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Text(action.subtitle)
                        .font(HomeFont.medium(12))
                        .foregroundStyle(subtitleColor)
                        .multilineTextAlignment(.leading)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                        .minimumScaleFactor(0.90)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.top, PPSpace.sm)
                .padding(.horizontal, PPSpace.sm)

                Spacer(minLength: PPSpace.xs)

                manageRow
                    .padding(.horizontal, PPSpace.sm)
                    .padding(.bottom, PPSpace.sm)
            }
            .frame(maxWidth: .infinity)
            .frame(
                width: dynamicTypeSize.isAccessibilitySize
                    ? nil
                    : regularWidth
            )
            .frame(
                minHeight: dynamicTypeSize.isAccessibilitySize
                    ? 328
                    : compactHeight
            )
            .frame(
                height: dynamicTypeSize.isAccessibilitySize
                    ? nil
                    : compactHeight
            )
            .background {
                PPWaveCardBG(
                    animationEnabled: !reduceMotion && !verticalScrollActive,
                    shape: .rounded,
                    cornerRadius: HomeVisualTokens.quickActionCorner,
                    accentColorOverride: UIColor(actionAccent)
                )
            }
            .clipShape(cardShape)
            .overlay {
                cardShape.stroke(
                    HomeVisualTokens.cardBorder(
                        colorScheme: colorScheme,
                        contrast: contrast
                    ),
                    lineWidth: HomeVisualTokens.cardBorderWidth(
                        contrast: contrast
                    )
                )
            }
            .shadow(
                color: contrast == .increased ? .clear : PPShadow.subtle.color,
                radius: contrast == .increased ? 0 : PPShadow.subtle.radius,
                x: PPShadow.subtle.x,
                y: contrast == .increased ? 0 : PPShadow.subtle.y
            )
            .overlay(alignment: .topLeading) {
                pawBadge
                    .padding(PPSpace.md)
            }
            .contentShape(cardShape)
        }
        .buttonStyle(HomeCardPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(action.title)
        .accessibilityHint(action.subtitle)
    }

    /// The portrait's ambient halo breathes on the hero's own 3.8s rhythm —
    /// one living signal that this card is about a living being. Reduce Motion
    /// and Increased Contrast hold it still; leaving the row ends the loop.
    private var animationArea: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            actionAccent.opacity(
                                colorScheme == .dark ? 0.26 : 0.17
                            ),
                            actionAccent.opacity(
                                colorScheme == .dark ? 0.12 : 0.07
                            ),
                            actionAccent.opacity(0),
                        ],
                        center: .center,
                        startRadius: 0,
                        endRadius: animationHaloSize * 0.62
                    )
                )
                .overlay {
                    Circle().stroke(
                        actionAccent.opacity(
                            contrast == .increased ? 0.48 : 0.14
                        ),
                        lineWidth: contrast == .increased ? 1.5 : 0.8
                    )
                }
                .frame(
                    width: animationHaloSize * 1.18,
                    height: animationHaloSize * 1.18
                )
                .scaleEffect(haloBreathing ? 1.03 : 0.97)
                .opacity(haloBreathing ? 1 : 0.85)

            if petImageIdentity == nil ||
                loadedPetImageIdentity != petImageIdentity {
                fallbackPetArtwork
            }

            if let petImageURL, let petImageIdentity {
                petPhoto(
                    urlString: petImageURL,
                    identity: petImageIdentity
                )
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: animationHaloSize * 1.18)
        .onAppear(perform: startHaloBreath)
        .onDisappear(perform: stopHaloBreath)
        .onChange(of: verticalScrollActive) { active in
            if active {
                stopHaloBreath()
            } else {
                startHaloBreath()
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func startHaloBreath() {
        guard !reduceMotion,
              !verticalScrollActive,
              contrast != .increased,
              !haloBreathing else { return }
        withAnimation(
            .easeInOut(duration: 3.8).repeatForever(autoreverses: true)
        ) {
            haloBreathing = true
        }
    }

    private func stopHaloBreath() {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            haloBreathing = false
        }
    }

    @ViewBuilder
    private var fallbackPetArtwork: some View {
        if reduceMotion {
            Image("pawprint")
                .resizable()
                .aspectRatio(contentMode: .fit)
                .foregroundStyle(actionAccent)
                .frame(
                    width: animationHaloSize * 0.66,
                    height: animationHaloSize * 0.66
                )
        } else {
            HomeHeroLottieRepresentable(
                animationName: "LottieAnimations/Loader cat.json",
                loadsFromFirebase: true,
                playbackEnabled: !verticalScrollActive
            )
            .frame(
                width: animationViewSize,
                height: animationViewSize
            )
            .clipShape(Circle())
        }
    }

    private func petPhoto(
        urlString: String,
        identity: String
    ) -> some View {
        AppRemoteImage(
            urlString: urlString,
            cacheKey: "home-priority-pet|\(identity)",
            displaySize: CGSize(
                width: animationHaloSize,
                height: animationHaloSize
            ),
            contentMode: .fill,
            retryCount: 2,
            fadeDuration: 0.20,
            showsRetryAction: false,
            onImageLoaded: { _ in
                DispatchQueue.main.async {
                    loadedPetImageIdentity = identity
                }
            }
        ) {
            Color.clear
        } failurePlaceholder: {
            Color.clear
        }
        .frame(
            width: animationHaloSize,
            height: animationHaloSize
        )
        .clipShape(Circle())
        .overlay {
            Circle().stroke(
                Color.homeRaisedSurface.opacity(
                    contrast == .increased ? 1 : 0.88
                ),
                lineWidth: contrast == .increased ? 2.5 : 2
            )
        }
        .id(identity)
    }

    private var pawBadge: some View {
        Image("pawsmall")
            .font(.system(size: 16, weight: .bold))
            .foregroundStyle(actionAccent)
            .frame(
                width: HomeVisualTokens.iconContainerSize,
                height: HomeVisualTokens.iconContainerSize
            )
            .background(
                Color.homeRaisedSurface.opacity(0.8),
                in: RoundedRectangle(
                    cornerRadius: HomeVisualTokens.quickActionIconCorner,
                    style: .continuous
                )
            )
            .overlay {
                RoundedRectangle(
                    cornerRadius: HomeVisualTokens.quickActionIconCorner,
                    style: .continuous
                )
                .stroke(
                    actionAccent.opacity(
                        contrast == .increased ? 0.48 : 0.14
                    ),
                    lineWidth: contrast == .increased ? 1.5 : 0.8
                )
            }
            .shadow(
                color: actionAccent.opacity(0.12),
                radius: 6,
                y: 3
            )
            .accessibilityHidden(true)
    }
}

private struct HomeSecondaryActionCard: View {
    let action: HomePriorityAction
    let compactHeight: CGFloat
    var isDoubleWidth: Bool = false
    let onSelect: (HomePriorityAction) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var cardShape: RoundedRectangle {
        RoundedRectangle(
            cornerRadius: HomeVisualTokens.quickActionCorner,
            style: .continuous
        )
    }

    private var subtitleColor: Color {
        Color.homeTextSecondary.opacity(
            contrast == .increased
                ? 1
                : (colorScheme == .dark ? 0.88 : 0.82)
        )
    }

    var body: some View {
        Button {
            onSelect(action)
        } label: {
            cardContent
            .frame(maxWidth: .infinity)
            .frame(
                minHeight: dynamicTypeSize.isAccessibilitySize
                    ? 92
                    : compactHeight
            )
            .frame(
                height: dynamicTypeSize.isAccessibilitySize
                    ? nil
                    : compactHeight
            )
            .background(Color.homeSurface, in: cardShape)
            .overlay {
                cardShape.stroke(
                    HomeVisualTokens.cardBorder(
                        colorScheme: colorScheme,
                        contrast: contrast
                    ),
                    lineWidth: HomeVisualTokens.cardBorderWidth(
                        contrast: contrast
                    )
                )
            }
            .shadow(
                color: contrast == .increased ? .clear : PPShadow.subtle.color,
                radius: contrast == .increased ? 0 : PPShadow.subtle.radius,
                x: PPShadow.subtle.x,
                y: contrast == .increased ? 0 : PPShadow.subtle.y
            )
            .contentShape(cardShape)
        }
        .buttonStyle(HomeCardPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(action.title)
        .accessibilityHint(action.subtitle)
    }

    @ViewBuilder
    private var cardContent: some View {
        if dynamicTypeSize.isAccessibilitySize {
            HStack(spacing: PPSpace.md) {
                actionIcon(size: HomeVisualTokens.iconContainerSize)

                expandedActionCopy

                Spacer(minLength: PPSpace.xs)

                directionIndicator(size: 32)
            }
            .padding(PPSpace.md)
        } else {
            ZStack(alignment: .topTrailing) {
                VStack(alignment: .leading, spacing: PPSpace.xxs) {
                    actionMedallion

                    Spacer(minLength: PPSpace.xs)

                    Text(action.title)
                        .font(HomeFont.bold(isDoubleWidth ? 16 : 15))
                        .foregroundStyle(Color.homeTextPrimary)
                        .multilineTextAlignment(.leading)
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if !action.subtitle.isEmpty {
                        Text(action.subtitle)
                            .font(HomeFont.medium(isDoubleWidth ? 12 : 11))
                            .foregroundStyle(subtitleColor)
                            .multilineTextAlignment(.leading)
                            .lineLimit(1)
                            .minimumScaleFactor(0.84)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }

                directionIndicator(size: 18)
            }
            .padding(.horizontal, HomeVisualTokens.discoveryCardContentInset)
            .padding(.vertical, HomeVisualTokens.discoveryCardVerticalInset)
        }
    }

    /// Every discovery tile uses the same calm 44pt semantic icon seat; the
    /// glyph carries category meaning while the card surface stays neutral.
    private var actionMedallion: some View {
        actionIcon(size: HomeVisualTokens.iconContainerSize)
    }

    private var expandedActionCopy: some View {
        VStack(alignment: .leading, spacing: PPSpace.xxs) {
            Text(action.title)
                .font(HomeFont.bold(18))
                .foregroundStyle(Color.homeTextPrimary)
                .lineLimit(2)
                .minimumScaleFactor(0.76)

            if !action.subtitle.isEmpty {
                Text(action.subtitle)
                    .font(HomeFont.medium(14))
                    .foregroundStyle(subtitleColor)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func actionIcon(size: CGFloat) -> some View {
        let glyphSize: CGFloat = dynamicTypeSize.isAccessibilitySize ? 18 : 16
        return actionGlyph(pointSize: glyphSize)
            .frame(width: size, height: size)
            .background(
                accentColor.opacity(
                    colorScheme == .dark ? 0.20 : 0.11
                ),
                in: RoundedRectangle(
                    cornerRadius: HomeVisualTokens.quickActionIconCorner,
                    style: .continuous
                )
            )
            .overlay {
                RoundedRectangle(
                    cornerRadius: HomeVisualTokens.quickActionIconCorner,
                    style: .continuous
                )
                .stroke(
                    accentColor.opacity(
                        contrast == .increased ? 0.56 : 0.12
                    ),
                    lineWidth: contrast == .increased ? 1.5 : 0.7
                )
            }
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private func actionGlyph(pointSize: CGFloat) -> some View {
        if action.id == "food" || resolvedSymbol == "pet-food" {
            Image("pet-food")
                .renderingMode(.template)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: pointSize, height: pointSize)
                .foregroundStyle(accentColor)
        } else {
            Image(systemName: resolvedSymbol)
                .font(.system(size: pointSize, weight: .bold))
                .foregroundStyle(accentColor)
        }
    }

    private func directionIndicator(size: CGFloat) -> some View {
        Image(systemName: "chevron.forward")
            .font(
                .system(
                    size: dynamicTypeSize.isAccessibilitySize ? 9 : 8,
                    weight: .bold
                )
            )
            .foregroundStyle(
                accentColor.opacity(contrast == .increased ? 1 : 0.88)
            )
            .flipsForRightToLeftLayoutDirection(true)
            .frame(width: size, height: size)
            .background(
                Color.homeSurface.opacity(
                    colorScheme == .dark ? 0.72 : 0.90
                ),
                in: Circle()
            )
            .overlay {
                Circle().stroke(
                    accentColor.opacity(
                        contrast == .increased ? 0.52 : 0.115
                    ),
                    lineWidth: contrast == .increased ? 1.5 : 0.7
                )
            }
            .accessibilityHidden(true)
    }

    private var resolvedSymbol: String {
        switch action.id {
        case "shop": return "bag.fill"
        case "food": return "pet-food"
        case "ads": return "heart.fill"
        case "pharmacy": return "pills.fill"
        case "vet": return "cross.case.fill"
        case "services": return "hands.sparkles.fill"
        case "adopt": return "pawprint.fill"
        default: return action.systemImage
        }
    }

    private var accentColor: Color {
        HomeQuickActionTone.accent(for: action)
    }
}

struct HomeCardPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.985 : 1)
            .opacity(configuration.isPressed ? 0.92 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

// MARK: - Home MainKinds Scope Thread

/// A quiet reading-direction cue. It responds once to a new browsing scope;
/// it does not run a perpetual loading-like shimmer while Home is idle.
@available(iOS 15.0, *)
struct HomeMainKindsScopeThread: View {
    let accent: Color
    let selectedCategoryID: Int?
    let isRightToLeft: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControlEnabled
    @Environment(\.scenePhase) private var scenePhase

    @State private var travel: CGFloat = 0

    private var shouldAnimate: Bool {
        scenePhase == .active
            && !reduceMotion
            && !voiceOverEnabled
            && !switchControlEnabled
            && contrast != .increased
    }

    private var animationKey: String {
        let scope = selectedCategoryID.map { String($0) } ?? "all"
        return "\(scope):\(isRightToLeft):\(shouldAnimate)"
    }

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let signalWidth = min(28, max(12, width * 0.18))
            let startX = isRightToLeft
                ? width + signalWidth / 2
                : -signalWidth / 2
            let endX = isRightToLeft
                ? -signalWidth / 2
                : width + signalWidth / 2

            ZStack {
                Rectangle()
                    .fill(
                        contrast == .increased
                            ? Color.ppTextPrimary
                            : Color.ppSeparator.opacity(colorScheme == .dark ? 0.66 : 0.72)
                    )
                    .frame(height: contrast == .increased ? 2 : 1)

                if contrast != .increased {
                    Rectangle()
                        .fill(
                            LinearGradient(
                                stops: [
                                    .init(color: accent.opacity(0.68), location: 0),
                                    .init(color: accent.opacity(0.22), location: 0.28),
                                    .init(color: .clear, location: 0.72)
                                ],
                                startPoint: isRightToLeft ? .trailing : .leading,
                                endPoint: isRightToLeft ? .leading : .trailing
                            )
                        )
                        .frame(height: 1)
                }

                if shouldAnimate && width > 0 {
                    Capsule(style: .continuous)
                        .fill(accent)
                        .frame(width: signalWidth, height: 2)
                        .shadow(
                            color: reduceTransparency ? .clear : accent.opacity(0.30),
                            radius: reduceTransparency ? 0 : 3
                        )
                        .position(
                            x: startX + (endX - startX) * travel,
                            y: 8
                        )
                }
            }
            .frame(width: width, height: 16)
            .clipped()
        }
        .frame(maxWidth: .infinity)
        .frame(height: 16)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: animationKey) {
            withTransaction(Transaction(animation: nil)) {
                travel = 0
            }
            guard shouldAnimate else { return }

            do {
                try await Task.sleep(nanoseconds: 40_000_000)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }

            withAnimation(.easeOut(duration: 0.72)) {
                travel = 1
            }
        }
    }
}

// MARK: - Home category portraits

// Keep the same numeric artwork keys as the hero. The small bundled portraits
// are available on the first frame, even before the catalog image cache warms.
private extension HomeHeroPetArt {
    var railBackdrop: Color {
        switch self {
        case .bird:                 return Color(hex: 0xDAF2F4)
        case .falcon, .sugarGlider: return Color(hex: 0xECEBF2)
        case .cat, .hamster:        return Color(hex: 0xFBEADA)
        case .dog, .turtle:         return Color(hex: 0xE7EFEB)
        case .horse, .monkey:       return Color(hex: 0xFAE7D6)
        case .camel:                return Color(hex: 0xF9E8D5)
        case .gazelle:              return Color(hex: 0xE5EFE8)
        case .sheep, .lopRabbit:    return Color(hex: 0xE3EBF7)
        case .fish:                 return Color(hex: 0xDEF0F6)
        case .rabbit:               return Color(hex: 0xF6E9EE)
        }
    }

    var railScale: CGFloat {
        switch self {
        case .falcon: return 1.07
        case .gazelle: return 1.06
        case .sheep, .horse, .camel: return 1.04
        case .dog: return 1.02
        case .fish: return 0.95
        default: return 1
        }
    }
}

enum HomeCategoryRailStyle {
    case portraits
    case circularPortraits
    case guestUnderline
    case guestPortraits
    case spotlight
}

private struct HomeCategoryCellWidthsPreferenceKey: PreferenceKey {
    static var defaultValue: [String: CGFloat] = [:]

    static func reduce(value: inout [String: CGFloat], nextValue: () -> [String: CGFloat]) {
        value.merge(nextValue(), uniquingKeysWith: { _, latest in latest })
    }
}

@available(iOS 15.0, *)
struct HomeCategoriesStripView: View {
    let categories: [HomeCategoryModel]
    let selectedCategoryID: Int?
    let accent: Color?
    var selectionAccent: Color? = nil
    let isRightToLeft: Bool
    let reduceMotion: Bool
    let onSelect: (HomeCategoryModel?) -> Void
    var accessibilityPrefix = "home.mainKind"
    var showsHeading = true
    var style: HomeCategoryRailStyle = .portraits

    private var embeddedInGuestHero: Bool { style == .guestUnderline || style == .guestPortraits }

    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControlEnabled
    @Environment(\.homeShelfViewportWidth) private var viewportWidth
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @ScaledMetric(relativeTo: .subheadline) private var latinCaptionSize: CGFloat = 14
    @ScaledMetric(relativeTo: .title3) private var guestArabicSize: CGFloat = 19
    @ScaledMetric(relativeTo: .body) private var guestLatinSize: CGFloat = 16
    @Namespace private var guestUnderline
    @State private var measuredRailViewportWidth: CGFloat = 0
    @State private var measuredCellWidths: [String: CGFloat] = [:]
    @State private var selectionScrollTrigger: Int = 0

    private var railHorizontalInset: CGFloat {
        embeddedInGuestHero ? GuestTabs.inset : PPSpace.base
    }

    // Only the embedded guest strip uses the names-only layout. Measure both
    // weights together so switching the active animal never moves its neighbors.
    private struct GuestTabs {
        static let inset = PPSpace.md + PPSpace.xxs
        static let spacing: CGFloat = 3
        static let markerOverhang: CGFloat = 1.5
        let medium: Font
        let bold: Font
        let width: CGFloat
        let scrollAnchor: UnitPoint
    }

    private var guestTabLayout: GuestTabs? {
        guard style == .guestUnderline else { return nil }
        func font(_ name: String, weight: UIFont.Weight) -> UIFont {
            if isRightToLeft, let face = UIFont(name: name, size: guestArabicSize) { return face }
            return .systemFont(ofSize: isRightToLeft ? guestArabicSize : guestLatinSize, weight: weight)
        }
        let medium = font("Beiruti-Medium", weight: .medium)
        let bold = font("Beiruti-Bold", weight: .bold)
        func measure(_ title: String) -> CGFloat {
            let text = title as NSString
            return ceil(max(text.size(withAttributes: [.font: medium]).width,
                            text.size(withAttributes: [.font: bold]).width))
        }
        let all = HomeModelAdapter.localized("All", fallback: "All")
        let widest = categories.reduce(measure(all)) { max($0, measure($1.title)) }
        let available = max(HomeVisualTokens.minimumTouchTarget, viewportWidth - 2 * GuestTabs.inset)
        let minimum = max(54, widest + 2 * (PPSpace.xs + GuestTabs.markerOverhang))
        let gap = GuestTabs.spacing
        let slots = max(1, Int((available + gap) / (minimum + gap)))
        let width = (available + gap) / CGFloat(slots) - gap

        // With an even count, centering a name would cut two other names in half.
        let shift = slots.isMultiple(of: 2) ? (width + gap) / (2 * (viewportWidth - width)) : 0
        let anchor = UnitPoint(x: 0.5 + (isRightToLeft ? shift : -shift), y: 0.5)
        return GuestTabs(medium: Font(medium as CTFont), bold: Font(bold as CTFont),
                         width: width, scrollAnchor: anchor)
    }

    // Keep about five complete portraits and a hint of the next one on a phone.
    // Captions can grow beyond this minimum without shrinking the artwork.
    private var portraitSide: CGFloat { min(61, max(51, viewportWidth * 0.14)) }
    private var minimumCellWidth: CGFloat { min(76, max(56, viewportWidth * 0.155)) }

    private var captionInk: Color {
        if contrast == .increased { return .ppTextPrimary }
        return scheme == .dark ? Color(hex: 0xE3E0E7) : Color(hex: 0x4C474D)
    }

    // Respect the selected category accent on the actual surface behind it.
    private var selectionInk: Color {
        guard let selectionAccent, contrast != .increased else { return .ppAccentText }
        let traits = UITraitCollection(userInterfaceStyle: scheme == .dark ? .dark : .light)
        func luminance(_ value: UIColor) -> CGFloat? {
            let color = value.resolvedColor(with: traits)
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, alpha: CGFloat = 0
            guard color.getRed(&r, green: &g, blue: &b, alpha: &alpha), alpha == 1 else { return nil }
            func linear(_ c: CGFloat) -> CGFloat {
                c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
        }
        let background = embeddedInGuestHero ? Color.ppSurface : Color.homeCanvas
        guard let ink = luminance(UIColor(selectionAccent)),
              let canvas = luminance(UIColor(background)),
              (max(ink, canvas) + 0.05) / (min(ink, canvas) + 0.05) >= 4.5
        else { return .ppAccentText }
        return selectionAccent
    }

    private var motionIsDisabled: Bool {
        reduceMotion || voiceOverEnabled || switchControlEnabled
    }

    private var selectionAnimation: Animation? {
        motionIsDisabled ? nil : .spring(response: 0.30, dampingFraction: 0.84, blendDuration: 0.04)
    }

    private func scrollID(for category: HomeCategoryModel?) -> String {
        guard let category else { return "cat-strip-all" }
        return "cat-strip-\(category.id)"
    }

    private var selectedScrollID: String {
        guard let selectedCategoryID,
              let match = categories.first(where: { HomeModelAdapter.mainKindID($0.raw) == selectedCategoryID })
        else { return "cat-strip-all" }
        return "cat-strip-\(match.id)"
    }

    /// Computes the horizontal scroll anchor that aligns the target item's leading edge
    /// with the rail's leading edge plus `railHorizontalInset` in both LTR and RTL.
    private func leadingInsetAnchor(for targetScrollID: String, guestTabs: GuestTabs?) -> UnitPoint {
        let containerWidth = measuredRailViewportWidth > 1 ? measuredRailViewportWidth : max(viewportWidth, 1)
        let fallbackWidth: CGFloat
        if let guestTabs {
            fallbackWidth = guestTabs.width
        } else if style == .spotlight {
            let slotWidth = containerWidth * 0.22
            fallbackWidth = min(88, max(68, slotWidth - 9))
        } else {
            fallbackWidth = minimumCellWidth
        }
        let itemWidth = measuredCellWidths[targetScrollID] ?? fallbackWidth
        let scrollableSpan = max(containerWidth - itemWidth, 1)
        let insetFraction = min(max(railHorizontalInset / scrollableSpan, 0), 0.5)
        let anchorX = isRightToLeft ? (1.0 - insetFraction) : insetFraction
        return UnitPoint(x: anchorX, y: 0.5)
    }

    var body: some View {
        let guestTabs = guestTabLayout
        let layoutWidth: CGFloat? = style == .spotlight ? viewportWidth : guestTabs?.width
        return VStack(alignment: .leading, spacing: 0) {
            if showsHeading {
                Text(HomeModelAdapter.localized("home_browse_by_category", fallback: "Browse by category"))
                    .font(HomeFont.medium(14))
                    .foregroundStyle(Color.homeTextSecondary)
                    .padding(.horizontal, HomeVisualTokens.contentHorizontalMargin)
                    .padding(.bottom, PPSpace.xs)
                    .accessibilityAddTraits(.isHeader)
            }

            ScrollViewReader { proxy in
                speciesRail(guestTabs)
                    .onAppear {
                        scrollToSelection(proxy, guestTabs: guestTabs, animated: false)
                    }
                    .onChange(of: selectedCategoryID) { _ in
                        scrollToSelection(proxy, guestTabs: guestTabs, animated: true)
                    }
                    .onChange(of: selectionScrollTrigger) { _ in
                        scrollToSelection(proxy, guestTabs: guestTabs, animated: true)
                    }
                    .onChange(of: categories.map(\.id)) { _ in
                        scrollToSelection(proxy, guestTabs: guestTabs, animated: false)
                    }
                    .onChange(of: dynamicTypeSize) { _ in
                        scrollToSelection(proxy, guestTabs: guestTabs, animated: false)
                    }
                    .onChange(of: layoutWidth) { _ in
                        scrollToSelection(proxy, guestTabs: guestTabs, animated: false)
                    }
                    .onChange(of: isRightToLeft) { _ in
                        scrollToSelection(proxy, guestTabs: guestTabs, animated: false)
                    }
            }
        }
        .environment(\.layoutDirection, isRightToLeft ? .rightToLeft : .leftToRight)
        .accessibilityElement(children: .contain)
    }

    private func speciesRail(_ guestTabs: GuestTabs?) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            railItems(guestTabs)
                .padding(.horizontal, railHorizontalInset)
        }
        .background {
            GeometryReader { proxy in
                Color.clear
                    .allowsHitTesting(false)
                    .onAppear { updateMeasuredViewportWidth(proxy.size.width) }
                    .onChange(of: proxy.size.width) { newWidth in
                        updateMeasuredViewportWidth(newWidth)
                    }
            }
        }
        .onPreferenceChange(HomeCategoryCellWidthsPreferenceKey.self) { widths in
            guard widths != measuredCellWidths else { return }
            measuredCellWidths = widths
        }
        .overlay {
            if !embeddedInGuestHero && !reduceTransparency && contrast != .increased {
                HStack(spacing: 0) {
                    edgeFade(from: .leading, to: .trailing)
                    Spacer(minLength: 0)
                    edgeFade(from: .trailing, to: .leading)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
    }

    private func edgeFade(from start: UnitPoint, to end: UnitPoint) -> some View {
        LinearGradient(colors: [.homeCanvas, .homeCanvas.opacity(0)], startPoint: start, endPoint: end)
            .frame(width: PPSpace.base)
    }

    private func railItems(_ guestTabs: GuestTabs?) -> some View {
        let selected: Int? = selectedCategoryID.flatMap { id in
            categories.contains { HomeModelAdapter.mainKindID($0.raw) == id } ? id : nil
        }
        return HStack(alignment: embeddedInGuestHero ? .bottom : .top,
                      spacing: style == .guestUnderline ? GuestTabs.spacing : PPSpace.sm) {
            categoryCell(nil, title: HomeModelAdapter.localized("All", fallback: "All"),
                         art: .allCategoriesPortrait, isSelected: selected == nil, guestTabs: guestTabs)
                .id("cat-strip-all")
            ForEach(categories) { category in
                let kindID = HomeModelAdapter.mainKindID(category.raw)
                categoryCell(category, title: category.title,
                             art: HomeHeroPetArt(rawValue: kindID), isSelected: selected == kindID,
                             guestTabs: guestTabs)
                    .id("cat-strip-\(category.id)")
            }
        }
        .padding(.vertical, style == .guestUnderline ? 0 : PPSpace.xs)
    }

    private func guestTabLabel(_ title: String, tabs: GuestTabs, isSelected: Bool, ink: Color) -> some View {
        ZStack {
            Text(verbatim: title).font(tabs.bold).hidden()
            Text(verbatim: title)
                .font(isSelected ? tabs.bold : tabs.medium)
                .foregroundStyle(ink)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, GuestTabs.markerOverhang)
        .padding(.top, 9)
        .padding(.bottom, PPSpace.md)
        .frame(minWidth: PPSpace.xl, minHeight: PPSpace.xxxxl)
        .overlay(alignment: .bottom) {
            if isSelected {
                Capsule()
                    .fill(ink)
                    .matchedGeometryEffect(id: "selectedCategory", in: guestUnderline)
                    .frame(height: contrast == .increased ? 4 : 3.5)
                    .padding(.bottom, PPSpace.xxs)
                    .transition(.identity)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, PPSpace.xs)
        .frame(width: tabs.width)
        .contentShape(Rectangle())
        .animation(motionIsDisabled ? nil : .timingCurve(0.23, 0.81, 0.22, 1, duration: 0.25),
                   value: selectedCategoryID)
    }

    // The signed-in rail puts one inverse frame behind both the image and its
    // name. Reserve the same footprint before selection and while art loads.
    private var spotlightFill: Color {
        if contrast == .increased { return .ppTextPrimary }
        return scheme == .dark ? Color(hex: 0xF4F1F4) : Color(hex: 0x26242A)
    }

    private var spotlightInk: Color {
        if contrast == .increased { return .ppSurface }
        return scheme == .dark ? Color(hex: 0x221F24) : .white
    }

    private func spotlightLabel(
        _ category: HomeCategoryModel?, title: String, art: HomeHeroPetArt?, isSelected: Bool
    ) -> some View {
        let width = viewportWidth * 0.22
        let side = min(79, max(62, width - PPSpace.base))
        let minimumWidth = min(88, max(68, width - 9))
        let tint = (category == nil ? nil : art?.railBackdrop) ?? Color(hex: 0xEDEAED)
        let lift = isSelected && !motionIsDisabled
        return VStack(spacing: 3) {
            Group {
                if let category {
                    categoryArtwork(category, art: art, side: side, isSelected: isSelected)
                } else {
                    Image(systemName: "pawprint.fill")
                        .resizable()
                        .scaledToFit()
                        .foregroundStyle(isSelected ? spotlightInk : Color(hex: 0x67616B))
                        .frame(width: side * 0.46, height: side * 0.46)
                        .offset(y: side * 0.08)
                }
            }
            .frame(width: side * 0.98, height: side)
            .background {
                PPUniversalMediaRoundedShape(topRadius: side / 2, bottomRadius: 0)
                    .fill(tint)
                    .offset(y: side * 0.19)
                    .opacity(isSelected ? 0 : 1)
            }
            .clipShape(PPUniversalMediaRoundedShape(topRadius: 0, bottomRadius: isSelected ? 14 : 17))
            .scaleEffect(lift ? 1.035 : 1, anchor: .bottom)
            .offset(y: lift ? -0.5 : 0)
            .frame(width: side, height: side)
            .accessibilityHidden(true)

            ZStack {
                Text(verbatim: title).font(captionFont(selected: true)).hidden()
                Text(verbatim: title)
                    .font(captionFont(selected: isSelected))
                    .foregroundStyle(isSelected ? spotlightInk : captionInk)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: max(side, viewportWidth - 2 * (PPSpace.base + PPSpace.xs)))
        }
        .padding(.horizontal, PPSpace.xs)
        .padding(.top, 1)
        .padding(.bottom, PPSpace.xs + PPSpace.xxs)
        .frame(minWidth: minimumWidth)
        .background {
            PPUniversalMediaRoundedShape(topRadius: 28, bottomRadius: PPCorner.medium)
                .fill(spotlightFill)
                .padding(.top, PPSpace.sm + PPSpace.xxs)
                .opacity(isSelected ? 1 : 0)
                .scaleEffect(isSelected || motionIsDisabled ? 1 : 0.94)
        }
        .contentShape(Rectangle())
        .animation(motionIsDisabled ? nil : .easeOut(duration: 0.22), value: isSelected)
    }

    private func categoryCell(
        _ category: HomeCategoryModel?, title: String, art: HomeHeroPetArt?, isSelected: Bool,
        guestTabs: GuestTabs?
    ) -> some View {
        let cellID = scrollID(for: category)
        let activeScale: CGFloat = (isSelected && !motionIsDisabled && guestTabs == nil && style != .spotlight) ? 1.04 : 1.0
        let activeOffsetY: CGFloat = (isSelected && !motionIsDisabled && guestTabs == nil && style != .spotlight) ? -2.0 : 0.0
        return Button {
            if isSelected {
                selectionScrollTrigger &+= 1
            }
            withAnimation(selectionAnimation) { onSelect(category) }
        } label: {
            categoryCellLabel(
                category,
                title: title,
                art: art,
                isSelected: isSelected,
                guestTabs: guestTabs
            )
            .scaleEffect(activeScale, anchor: .bottom)
            .offset(y: activeOffsetY)
            .animation(selectionAnimation, value: isSelected)
        }
        .background {
            GeometryReader { geometry in
                Color.clear.preference(
                    key: HomeCategoryCellWidthsPreferenceKey.self,
                    value: [cellID: geometry.size.width]
                )
            }
        }
        .buttonStyle(HomeCardPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityHint(Text(verbatim: guestLinkHint(for: category)))
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        .accessibilityIdentifier(category.map { "\(accessibilityPrefix).\($0.id)" } ?? "\(accessibilityPrefix).all")
    }

    @ViewBuilder
    private func categoryCellLabel(
        _ category: HomeCategoryModel?,
        title: String,
        art: HomeHeroPetArt?,
        isSelected: Bool,
        guestTabs: GuestTabs?
    ) -> some View {
        if let guestTabs {
            guestTabLabel(title, tabs: guestTabs, isSelected: isSelected,
                          ink: isSelected ? selectionInk : captionInk)
        } else if style == .spotlight {
            spotlightLabel(category, title: title, art: art, isSelected: isSelected)
        } else {
            let ink = isSelected ? selectionInk : captionInk
            VStack(spacing: 7) {
                portrait(category, art: art, isSelected: isSelected, ink: ink)
                    .padding(.top, PPSpace.xs + PPSpace.xxs)
                // Reserve the bold width so the neighboring targets stay put.
                ZStack {
                    Text(title).font(captionFont(selected: true)).hidden()
                    Text(title).font(captionFont(selected: isSelected))
                        .foregroundStyle(ink)
                }
                .fixedSize(horizontal: true, vertical: true)
            }
            .padding(.horizontal, 3)
            .frame(minWidth: minimumCellWidth, minHeight: HomeVisualTokens.minimumTouchTarget)
            .contentShape(Rectangle())
        }
    }

    private func guestLinkHint(for category: HomeCategoryModel?) -> String {
        guard embeddedInGuestHero else { return "" }
        return category == nil
            ? HomeModelAdapter.localized("home_guest_open_all_hint", fallback: "Opens all categories.")
            : HomeModelAdapter.localized("home_guest_open_listings_hint", fallback: "Opens listings for this animal.")
    }

    private func captionFont(selected: Bool) -> Font {
        if isRightToLeft {
            return selected ? HomeFont.bold(17) : HomeFont.medium(17)
        }
        return .system(size: latinCaptionSize, weight: selected ? .bold : .medium)
    }

    private func portrait(
        _ category: HomeCategoryModel?, art: HomeHeroPetArt?, isSelected: Bool, ink: Color
    ) -> some View {
        let side = portraitSide
        let showsPaw = category == nil && (style == .circularPortraits || style == .guestPortraits)
        let fillTint = showsPaw ? Color.ppSecondarySurface : (art?.railBackdrop ?? Color(hex: 0xEDEAED))
        let ringLineWidth: CGFloat = contrast == .increased ? 3 : 2.25
        let ringScale: CGFloat = (isSelected || motionIsDisabled) ? 1.0 : 0.84
        let artworkLiftScale: CGFloat = (isSelected && !motionIsDisabled) ? 1.05 : 1.0
        let shadowColor: Color = (isSelected && !motionIsDisabled && !reduceTransparency)
            ? ink.opacity(scheme == .dark ? 0.28 : 0.16)
            : Color.clear
        return Circle()
            .fill(fillTint)
            .frame(width: side, height: side)
            .overlay(alignment: .bottom) {
                portraitInnerContent(
                    category: category,
                    art: art,
                    side: side,
                    showsPaw: showsPaw,
                    isSelected: isSelected,
                    ink: ink
                )
                .scaleEffect(artworkLiftScale, anchor: .bottom)
            }
            .clipShape(Circle())
            .shadow(color: shadowColor, radius: 6, x: 0, y: 3)
            .overlay {
                Circle()
                    .strokeBorder(ink, lineWidth: ringLineWidth)
                    .padding(-PPSpace.xs)
                    .scaleEffect(ringScale)
                    .opacity(isSelected ? 1 : 0)
            }
            .animation(selectionAnimation, value: isSelected)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private func portraitInnerContent(
        category: HomeCategoryModel?,
        art: HomeHeroPetArt?,
        side: CGFloat,
        showsPaw: Bool,
        isSelected: Bool,
        ink: Color
    ) -> some View {
        if showsPaw {
            Image(systemName: "pawprint.fill")
                .resizable()
                .scaledToFit()
                .foregroundStyle(ink)
                .frame(width: side * 0.46, height: side * 0.46)
                .frame(width: side, height: side)
        } else {
            categoryArtwork(category, art: art, side: side, isSelected: isSelected)
        }
    }

    @ViewBuilder
    private func categoryArtwork(
        _ category: HomeCategoryModel?, art: HomeHeroPetArt?, side: CGFloat, isSelected: Bool
    ) -> some View {
        // The original portrait rail borrows dog artwork for All without changing its tap target.
        let imageSource = category ?? categories.first {
            HomeModelAdapter.mainKindID($0.raw) == HomeHeroPetArt.allCategoriesPortrait.rawValue
        }
        let resolvedImageURL = imageSource?.imageURL
        let fallbackImage = art.flatMap { UIImage(named: $0.fallbackAsset) } ?? imageSource?.localImage
        let activeSymbol = style == .spotlight ? spotlightInk : Color.ppPrimary
        let fallback = Group {
            if let fallbackImage {
                Image(uiImage: fallbackImage)
                    .resizable()
                    .scaledToFit()
            } else {
                Image(systemName: HomeCategoryModel.indicatorSymbol(for: category))
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(isSelected ? activeSymbol : Color(hex: 0x67616B))
                    .frame(width: side * 0.57, height: side * 0.57)
            }
        }
        if resolvedImageURL == nil && fallbackImage == nil {
            fallback.frame(width: side, height: side)
        } else {
            Group {
                if let url = resolvedImageURL {
                    AppRemoteImage(
                        urlString: url,
                        displaySize: CGSize(width: side, height: side),
                        contentMode: .fit,
                        fadeDuration: 0,
                        showsRetryAction: false
                    ) {
                        fallback
                    } failurePlaceholder: {
                        fallback
                    }
                    .allowsHitTesting(false)
                } else {
                    fallback
                }
            }
            .frame(width: side, height: side * 0.98, alignment: .bottom)
            .scaleEffect(art?.railScale ?? 1, anchor: .bottom)
            .offset(y: side * 0.03)
        }
    }

    private func updateMeasuredViewportWidth(_ width: CGFloat) {
        guard width > 1, abs(measuredRailViewportWidth - width) > 0.5 else { return }
        measuredRailViewportWidth = width
    }

    private func scrollToSelection(_ proxy: ScrollViewProxy, guestTabs: GuestTabs?, animated: Bool) {
        let targetID = selectedScrollID
        let anchor = leadingInsetAnchor(for: targetID, guestTabs: guestTabs)
        if animated, let animation = selectionAnimation {
            withAnimation(animation) {
                proxy.scrollTo(targetID, anchor: anchor)
            }
        } else {
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                proxy.scrollTo(targetID, anchor: anchor)
            }
        }
    }
}

@available(iOS 15.0, *)
struct HomeCategoryRail: View {
    let categories: [HomeCategoryModel]
    let selectedID: Int?
    let entrancePresented: Bool
    let onSelect: (HomeCategoryModel?) -> Void
    let style: HomeCategoryRailStyle

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.layoutDirection) private var layoutDirection
    @State private var isExpanded = false
    @State private var viewportWidth: CGFloat = 0
    @ScaledMetric(relativeTo: .subheadline) private var captionFontSize: CGFloat = MainKindsCellV2Layout.captionPointSize

    private enum RailLayout {
        static let cellSpacing = PPSpace.md
        static let screenGutter = HomeVisualTokens.contentHorizontalMargin
        static let artworkTopInset = PPSpace.xs
        static let artworkBottomInset = PPSpace.xs
        static let horizontalCellWidthScale: CGFloat = 0.85
    }

    var body: some View {
        HomeCategoriesStripView(
            categories: categories,
            selectedCategoryID: selectedID,
            accent: selectedCategoryAccent,
            selectionAccent: selectedCategoryAccent,
            isRightToLeft: layoutDirection == .rightToLeft,
            reduceMotion: reduceMotion,
            onSelect: onSelect,
            showsHeading: false,
            style: style
        )
    }


    private var horizontalRail: some View {
        let cellSize = itemSize
        return GeometryReader { geometry in
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: RailLayout.cellSpacing) {
                        categoryCell(
                            nil,
                            entranceOrdinal: 0,
                            size: cellSize
                        )
                        .id(allCategoryScrollID)

                        ForEach(
                            Array(categories.enumerated()),
                            id: \.element.id
                        ) { index, category in
                            categoryCell(
                                category,
                                entranceOrdinal: index + 1,
                                size: cellSize
                            )
                            .id(scrollID(for: category))
                        }
                    }
                    .padding(.horizontal, RailLayout.screenGutter)
                    .padding(.top, RailLayout.artworkTopInset)
                    .padding(.bottom, RailLayout.artworkBottomInset)
                }
                .onAppear {
                    proxy.scrollTo(
                        selectedScrollID,
                        anchor: semanticLeadingAnchor(
                            viewportWidth: geometry.size.width
                        )
                    )
                }
                .onChange(of: selectedID) { _ in
                    let scrollAction = {
                        proxy.scrollTo(
                            selectedScrollID,
                            anchor: semanticLeadingAnchor(
                                viewportWidth: geometry.size.width
                            )
                        )
                    }
                    if reduceMotion {
                        scrollAction()
                    } else {
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.84, blendDuration: 0.04)) {
                            scrollAction()
                        }
                    }
                }
            }
        }
        .frame(
            height: cellSize.height
                + RailLayout.artworkTopInset
                + RailLayout.artworkBottomInset
        )
    }

    private var selectedScrollID: String {
        guard let selectedID,
              let category = categories.first(where: {
                  HomeModelAdapter.mainKindID($0.raw) == selectedID
              }) else {
            return allCategoryScrollID
        }
        return scrollID(for: category)
    }

    private func semanticLeadingAnchor(
        viewportWidth: CGFloat
    ) -> UnitPoint {
        let availableWidth = max(viewportWidth - itemSize.width, 1)
        let insetFraction = min(
            max(HomeVisualTokens.contentHorizontalMargin / availableWidth, 0),
            0.5
        )
        return UnitPoint(
            x: layoutDirection == .rightToLeft
                ? 1 - insetFraction
                : insetFraction,
            y: 0.5
        )
    }

    private var itemSize: CGSize {
        let width = viewportWidth > 1 ? viewportWidth : 390
        let itemWidth: CGFloat
        if dynamicTypeSize.isAccessibilitySize {
            itemWidth = min(
                max(176, captionFontSize * 7),
                max(176, width - RailLayout.screenGutter * 2)
            )
        } else if width >= 430 {
            itemWidth = 140 * RailLayout.horizontalCellWidthScale
        } else if width < 375 {
            itemWidth = 120 * RailLayout.horizontalCellWidthScale
        } else {
            itemWidth = 132 * RailLayout.horizontalCellWidthScale
        }
        return CGSize(
            width: itemWidth,
            height: MainKindsCellV2Layout.preferredHeight(
                width: itemWidth,
                titles: categoryTitles,
                fontSize: captionFontSize,
                expandedText: dynamicTypeSize.isAccessibilitySize
            )
        )
    }

    private var expandedGrid: some View {
        let rowHeight = gridItemHeight
        return LazyVGrid(
            columns: gridColumns,
            alignment: .leading,
            spacing: RailLayout.cellSpacing
        ) {
            responsiveGridCell(
                nil,
                entranceOrdinal: 0,
                height: rowHeight
            )
            .id(allCategoryScrollID)

            ForEach(
                Array(categories.enumerated()),
                id: \.element.id
            ) { index, category in
                responsiveGridCell(
                    category,
                    entranceOrdinal: index + 1,
                    height: rowHeight
                )
                .id(scrollID(for: category))
            }
        }
        .padding(.horizontal, RailLayout.screenGutter)
        .padding(.vertical, PPSpace.xs)
    }

    private var gridColumnCount: Int {
        let availableWidth = max(
            (viewportWidth > 1 ? viewportWidth : 390)
                - RailLayout.screenGutter * 2,
            1
        )
        if dynamicTypeSize.isAccessibilitySize {
            return dynamicTypeSize >= .accessibility3
                ? 1
                : max(1, min(2, Int((availableWidth + RailLayout.cellSpacing) / (160 + RailLayout.cellSpacing))))
        }
        return 3
    }

    private var gridColumns: [GridItem] {
        return Array(
            repeating: GridItem(
                .flexible(minimum: 0, maximum: .infinity),
                spacing: RailLayout.cellSpacing,
                alignment: .top
            ),
            count: gridColumnCount
        )
    }

    private var layoutActionTitle: String {
        HomeModelAdapter.localized(
            isExpanded ? "ShowLess" : "ShowAll",
            fallback: isExpanded ? "Show less" : "Show all"
        )
    }

    private var layoutTransition: AnyTransition {
        guard !reduceMotion else { return .identity }
        return .opacity.combined(
            with: .scale(
                scale: 0.985,
                anchor: .top
            )
        )
    }

    private func toggleLayout() {
        let update = {
            isExpanded.toggle()
        }
        guard !reduceMotion else {
            update()
            return
        }
        withAnimation(
            .spring(
                response: 0.46,
                dampingFraction: 0.86,
                blendDuration: 0.08
            ),
            update
        )
    }

    private var allCategoryScrollID: String {
        "home-main-kind-all"
    }

    /// Match the Shop card's existing preference exactly. The active marker
    /// uses the species accent only when the shared category-accent setting is
    /// enabled; otherwise it stays on the Pure Pets brand accent.
    private var selectedCategoryAccent: Color {
        guard UserDefaults.standard.bool(forKey: "pp.marketplace.usesMainKindAccentColors"),
              let selectedID,
              let category = categories.first(where: {
                  HomeModelAdapter.mainKindID($0.raw) == selectedID
              }) else {
            return Color.ppAccentText
        }
        return Color(uiColor: category.accent)
    }

    private func scrollID(for category: HomeCategoryModel) -> String {
        "home-main-kind-\(category.id)"
    }

    @ViewBuilder
    private func categoryCell(
        _ category: HomeCategoryModel?,
        entranceOrdinal: Int,
        size: CGSize
    ) -> some View {
        let categoryID = category.map {
            HomeModelAdapter.mainKindID($0.raw)
        }
        HomeMainKindCellV2Representable(
            category: category,
            selected: category == nil
                ? selectedID == nil
                : categoryID == selectedID,
            size: size,
            allPreviewKinds: category == nil
                ? categories.prefix(3).map(\.raw)
                : [],
            onSelect: {
                onSelect(category)
            }
        )
        .frame(width: size.width, height: size.height)
        .homeHorizontalCellReveal(
            ordinal: entranceOrdinal,
            entranceAlreadyPlayed: entrancePresented
        )
    }

    private func responsiveGridCell(
        _ category: HomeCategoryModel?,
        entranceOrdinal: Int,
        height: CGFloat
    ) -> some View {
        GeometryReader { geometry in
            categoryCell(
                category,
                entranceOrdinal: entranceOrdinal,
                size: geometry.size
            )
        }
        .frame(height: height)
    }

    private var categoryTitles: [String] {
        [Language.get("all", alter: nil) ?? ""] + categories.map(\.title)
    }

    private var gridItemHeight: CGFloat {
        let width = viewportWidth > 1 ? viewportWidth : 390
        let columnWidth = max(
            1, (width - RailLayout.screenGutter * 2
                - RailLayout.cellSpacing * CGFloat(gridColumnCount - 1)) / CGFloat(gridColumnCount)
        )
        return MainKindsCellV2Layout.preferredHeight(
            width: columnWidth, titles: categoryTitles, fontSize: captionFontSize,
            expandedText: dynamicTypeSize >= .xxxLarge
        )
    }

    private func updateViewportWidth(_ width: CGFloat) {
        guard width > 1, abs(viewportWidth - width) > 0.5 else { return }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            viewportWidth = width
        }
    }
}

// MARK: - MainKind Habitat — the species scope selector

// Design thesis
// -------------
// This rail is not a card grid. It is a *scope selector*: exactly one species
// governs every commerce rail below it, so "which one is active" is the single
// most consequential piece of state on Home. The retired pedestal whispered
// that state through three micro-signals — a 2pt ring, a 4pt shelf, and a
// 4.5% tint on a flat card — so selection never survived a squint.
//
// The habitat redesign turns selection into ONE causal event: the species'
// lamp switches on. A canopy of the species' own accent pours in from above
// the card, the artwork disc lifts toward the light on an accent-tinted
// shadow, a thin iris ring opens around the disc like a spotlight aperture,
// and the ground line rises to meet it with a soft glow. Idle habitats carry
// no outer ring at all — identity comes from the species-washed disc alone —
// so the rail reads as a spectrum of unlit habitats and the lit one is
// unmistakable from across the room.
//
// Ownership is unchanged: `HomeStore` still owns selection, persistence, the
// route, and the selection haptic. This view owns presentation and its press
// feedback only.

/// Press state published by `HomeMainKindHabitatButtonStyle`, so the disc and
/// the lamp react to touch while the caption stays typographically stable.
private struct HomeMainKindPressedKey: EnvironmentKey {
    static let defaultValue = false
}

private extension EnvironmentValues {
    var homeMainKindPressed: Bool {
        get { self[HomeMainKindPressedKey.self] }
        set { self[HomeMainKindPressedKey.self] = newValue }
    }
}

private struct HomeMainKindHabitatButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .environment(\.homeMainKindPressed, configuration.isPressed)
    }
}

private enum HomeMainKindHabitat {
    /// Clear lane reserved between the disc edge and the iris so the aperture
    /// ring can open without shifting layout.
    static let irisLane: CGFloat = 5

    static let idleRimWidth: CGFloat = 1
    static let selectedRimWidth: CGFloat = 1.5
    /// The aperture is now the only accent ring on a lit habitat, so it carries
    /// slightly more weight than the retired multi-ring treatment did.
    static let irisWidth: CGFloat = 2
    static let highContrastIrisWidth: CGFloat = 2.5

    static let groundReservedHeight: CGFloat = 4
    static let groundIdleHeight: CGFloat = 2
    static let groundSelectedWidthShare: CGFloat = 0.78
    static let groundIdleWidthShare: CGFloat = 0.34

    static let pressScale: CGFloat = 0.93
    static let pressDuration: Double = 0.12
    /// How far the disc rises toward the canopy when its species takes Home.
    static let selectedDiscLift: CGFloat = 1.06
    /// The whole lit tile rises a hair above the rail. Kept small enough to
    /// stay inside the rail's reserved shadow insets, so nothing reflows and
    /// no neighbour is clipped.
    static let selectedCardLift: CGFloat = 1.02

    // MARK: Scope mark

    /// Diameter is fixed rather than Dynamic Type scaled: the mark is a state
    /// glyph, VoiceOver already announces selection through `.isSelected`, and
    /// a growing badge would collide with the caption at AX sizes.
    static let scopeMarkDiameter: CGFloat = 26.6
    static let scopeMarkInset: CGFloat = PPSpace.sm
    static let scopeMarkRingWidth: CGFloat = 2
    static let scopeMarkGlyphScale: CGFloat = 0.44

    static let settleResponse: Double = 0.42
    static let settleDamping: Double = 0.82

    // MARK: Habitat card

    static let cardRadius: CGFloat = PPCorner.card - 4
    /// Interior breathing room the habitat keeps away from the card edge.
    static let cardContentInset: CGFloat = PPSpace.sm

    /// PP tokens resolve on `userInterfaceStyle` only
    /// (`UIColor.ppDynamicColor`), so appearance is the sole trait needed to
    /// resolve a colour. Increased contrast is handled explicitly by the views
    /// and by the required-ratio ladder below rather than through traits.
    static func traits(colorScheme: ColorScheme) -> UITraitCollection {
        UITraitCollection(
            userInterfaceStyle: colorScheme == .dark ? .dark : .light
        )
    }

    /// The soft card surface the habitat lives in.
    ///
    /// Neutral in every state, deliberately. Washing the selected card in the
    /// species accent made the lit tile read *paler* than its plain white
    /// neighbours — selection looked closer to a disabled state than an active
    /// one — and it spent the same colour on two different meanings, so
    /// "this is the bird habitat" and "the bird habitat is scoping Home" became
    /// indistinguishable. State now belongs to the brand-owned scope mark and
    /// to elevation; the accent is reserved for species identity.
    static func cardSurface(traits: UITraitCollection) -> UIColor {
        UIColor.ppSurfaceRaised.resolvedColor(with: traits)
    }

    /// The ring, shelf, and caption now sit on the card, so the species accent
    /// is judged against the card surface rather than the Home canvas. Ported
    /// from the retired UIKit cell so a low-contrast `kindColor` can never
    /// become an illegible ring or shelf.
    static func resolvedAccent(
        _ candidate: UIColor,
        traits: UITraitCollection,
        highContrast: Bool
    ) -> UIColor {
        let surface = UIColor.ppSurfaceRaised.resolvedColor(with: traits)
        let text = UIColor.ppTextPrimary.resolvedColor(with: traits)
        let brand = UIColor.ppPrimary.resolvedColor(with: traits)
        let required: CGFloat = highContrast ? 4.5 : 3

        let base = opaque(candidate.resolvedColor(with: traits)) ?? brand
        let ladder: [UIColor] = [
            base,
            blend(base, with: text, ratio: 0.62),
            brand,
            blend(brand, with: text, ratio: 0.58)
        ]
        for color in ladder where contrastRatio(color, surface) >= required {
            return color
        }
        return text
    }

    static func blend(
        _ first: UIColor,
        with second: UIColor,
        ratio: CGFloat
    ) -> UIColor {
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        guard first.getRed(&r1, green: &g1, blue: &b1, alpha: &a1),
              second.getRed(&r2, green: &g2, blue: &b2, alpha: &a2) else {
            return first
        }
        let amount = min(max(ratio, 0), 1)
        let inverse = 1 - amount
        return UIColor(
            red: (r1 * amount) + (r2 * inverse),
            green: (g1 * amount) + (g2 * inverse),
            blue: (b1 * amount) + (b2 * inverse),
            alpha: (a1 * amount) + (a2 * inverse)
        )
    }

    private static func opaque(_ color: UIColor) -> UIColor? {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0
        var alpha: CGFloat = 0
        if color.getRed(&red, green: &green, blue: &blue, alpha: &alpha) {
            guard alpha >= 0.12 else { return nil }
            return UIColor(red: red, green: green, blue: blue, alpha: 1)
        }
        var white: CGFloat = 0
        if color.getWhite(&white, alpha: &alpha) {
            guard alpha >= 0.12 else { return nil }
            return UIColor(white: white, alpha: 1)
        }
        return nil
    }

    private static func contrastRatio(
        _ first: UIColor,
        _ second: UIColor
    ) -> CGFloat {
        let lighter = max(luminance(first), luminance(second))
        let darker = min(luminance(first), luminance(second))
        return (lighter + 0.05) / (darker + 0.05)
    }

    private static func luminance(_ color: UIColor) -> CGFloat {
        guard let opaqueColor = opaque(color) else { return 0 }
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard opaqueColor.getRed(
            &red,
            green: &green,
            blue: &blue,
            alpha: &alpha
        ) else {
            return 0
        }
        func linear(_ component: CGFloat) -> CGFloat {
            component <= 0.03928
                ? component / 12.92
                : pow((component + 0.055) / 1.055, 2.4)
        }
        return (0.2126 * linear(red))
            + (0.7152 * linear(green))
            + (0.0722 * linear(blue))
    }
}

/// Resolved habitat geometry. Derived from the size the rail already grants a
/// cell, so the rail's scroll anchors, "show all" grid, and per-width density
/// contract are untouched by this redesign. The height shares account for the
/// soft card's interior inset, so the caption never crowds the card edge.
private struct HomeMainKindHabitatGeometry {
    let discDiameter: CGFloat
    let artworkSide: CGFloat
    let titleLineLimit: Int

    init(size: CGSize, isAccessibilitySize: Bool, isAllOption: Bool) {
        let width = max(size.width, 1)
        let height = max(size.height, 1)
        let isTall = height >= 140

        let ceiling: CGFloat
        let widthShare: CGFloat
        let heightShare: CGFloat
        if isAccessibilitySize {
            // Text owns the tile at accessibility sizes: the disc yields.
            ceiling = 42
            widthShare = 0.40
            heightShare = 0.24
        } else if isTall {
            ceiling = 84
            widthShare = 0.56
            heightShare = 0.46
        } else {
            ceiling = 72
            widthShare = 0.52
            heightShare = 0.42
        }

        let diameter = max(
            44,
            min(ceiling, min(width * widthShare, height * heightShare))
        )
        discDiameter = diameter.rounded()
        // The "all" affordance is a system glyph, not species artwork, so it
        // sits smaller inside the same disc.
        artworkSide = (discDiameter * (isAllOption ? 0.23 : 0.60) * 0.85).rounded()
        titleLineLimit = isAccessibilitySize ? 3 : 2
    }
}

/// The ground. One capsule per habitat: a quiet patch when the species is
/// available, a raised accent platform with a soft glow when it holds the
/// lamp — the floor rises to meet the lifted disc.
@available(iOS 15.0, *)
private struct HomeMainKindGround: View {
    let discDiameter: CGFloat
    let selected: Bool
    let accent: Color

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Capsule(style: .continuous)
            .fill(groundFill)
            .frame(width: width, height: height)
            .shadow(color: glowColor, radius: glowRadius, x: 0, y: 0)
            .frame(
                maxWidth: .infinity,
                minHeight: HomeMainKindHabitat.groundReservedHeight,
                alignment: .center
            )
    }

    private var groundFill: Color {
        guard !selected else { return .clear }
        return contrast == .increased ? .clear : accent.opacity(0.35)
    }

    /// The glow is light spilling off the raised ground, so increased contrast
    /// trades it for raw opacity the edge can survive outdoors.
    private var glowColor: Color {
        .clear
    }

    private var glowRadius: CGFloat {
        0
    }

    private var width: CGFloat {
        discDiameter * (
            selected
                ? HomeMainKindHabitat.groundSelectedWidthShare
                : HomeMainKindHabitat.groundIdleWidthShare
        )
    }

    private var height: CGFloat {
        selected
            ? HomeMainKindHabitat.groundReservedHeight
            : HomeMainKindHabitat.groundIdleHeight
    }
}

/// An ultra-premium semi-circle glass plate sitting below the category image on selected state.
/// Mixed with the MainKind accent color with a crystalline specular highlight.
@available(iOS 15.0, *)
private struct HomeMainKindSemiCirclePlate: View {
    let diameter: CGFloat
    let accent: Color
    let selected: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        SemiCirclePlateShape()
            .fill(plateFill)
            .overlay(
                SemiCirclePlateShape()
                    .strokeBorder(borderStroke, lineWidth: contrast == .increased ? 1.5 : 0.75)
            )
            .overlay(alignment: .top) {
                Capsule()
                    .fill(Color.white.opacity(colorScheme == .dark ? 0.70 : 0.85))
                    .frame(width: plateWidth * 0.85, height: 1.0)
                    .offset(y: 0.5)
            }
            .frame(width: plateWidth, height: plateHeight)
            .shadow(
                color: selected ? accent.opacity(colorScheme == .dark ? 0.35 : 0.20) : .clear,
                radius: 6,
                x: 0,
                y: 3
            )
            .opacity(selected ? 1 : 0)
            .scaleEffect(selected ? 1 : 0.65)
            .animation(
                reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.75),
                value: selected
            )
    }

    private var plateWidth: CGFloat {
        min(56, max(44, diameter * 0.96))
    }

    private var plateHeight: CGFloat {
        18
    }

    private var plateFill: some ShapeStyle {
        if reduceTransparency {
            return AnyShapeStyle(accent.opacity(colorScheme == .dark ? 0.32 : 0.22))
        }
        return AnyShapeStyle(
            LinearGradient(
                colors: [
                    accent.opacity(contrast == .increased ? 0.48 : (colorScheme == .dark ? 0.36 : 0.26)),
                    accent.opacity(contrast == .increased ? 0.32 : (colorScheme == .dark ? 0.22 : 0.14)),
                    accent.opacity(contrast == .increased ? 0.18 : (colorScheme == .dark ? 0.10 : 0.05))
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    private var borderStroke: Color {
        accent.opacity(contrast == .increased ? 0.85 : (colorScheme == .dark ? 0.45 : 0.32))
    }
}

/// Custom semi-circle plate shape with flat top and curved bottom arc.
@available(iOS 15.0, *)
private struct SemiCirclePlateShape: InsettableShape {
    var insetAmount: CGFloat = 0

    func inset(by amount: CGFloat) -> some InsettableShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }

    func path(in rect: CGRect) -> Path {
        let insetRect = rect.insetBy(dx: insetAmount, dy: insetAmount)
        var path = Path()
        let w = insetRect.width
        let h = insetRect.height
        let cornerRadius: CGFloat = max(1.0, 3.0 - insetAmount)

        path.move(to: CGPoint(x: insetRect.minX + cornerRadius, y: insetRect.minY))
        path.addLine(to: CGPoint(x: insetRect.maxX - cornerRadius, y: insetRect.minY))
        path.addQuadCurve(
            to: CGPoint(x: insetRect.maxX, y: insetRect.minY + cornerRadius),
            control: CGPoint(x: insetRect.maxX, y: insetRect.minY)
        )
        path.addCurve(
            to: CGPoint(x: insetRect.midX, y: insetRect.maxY),
            control1: CGPoint(x: insetRect.maxX, y: insetRect.minY + (h * 0.65)),
            control2: CGPoint(x: insetRect.minX + (w * 0.82), y: insetRect.maxY)
        )
        path.addCurve(
            to: CGPoint(x: insetRect.minX, y: insetRect.minY + cornerRadius),
            control1: CGPoint(x: insetRect.minX + (w * 0.18), y: insetRect.maxY),
            control2: CGPoint(x: insetRect.minX, y: insetRect.minY + (h * 0.65))
        )
        path.addQuadCurve(
            to: CGPoint(x: insetRect.minX + cornerRadius, y: insetRect.minY),
            control: CGPoint(x: insetRect.minX, y: insetRect.minY)
        )
        path.closeSubpath()
        return path
    }
}

/// The lamp. A cone of the species' accent pouring in from just above the
/// card's top edge: the single unmistakable signal that this habitat scopes
/// Home. It stays in the tree at zero opacity while idle so the light fades
/// in instead of popping, and pressing a lit habitat brightens the pour a
/// notch so the whole card answers the finger. Reduce Transparency swaps the
/// cone for an even flat tint; increased contrast deepens the pour so the
/// state survives glare.
@available(iOS 15.0, *)
private struct HomeMainKindCanopy: View {
    let accent: Color
    let selected: Bool
    let pressed: Bool
    let cardHeight: CGFloat
    let cardRadius: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        RoundedRectangle(cornerRadius: cardRadius, style: .continuous)
            .fill(pourStyle)
            .opacity(strength)
            .animation(pressAnimation, value: pressed)
            .allowsHitTesting(false)
    }

    private var pressAnimation: Animation? {
        reduceMotion
            ? nil
            : .easeOut(duration: HomeMainKindHabitat.pressDuration)
    }

    /// The cone: brightest just past the top edge and dissolved before the
    /// caption, so the light never taxes title legibility.
    private var pourStyle: AnyShapeStyle {
        if reduceTransparency {
            return AnyShapeStyle(accent)
        }
        return AnyShapeStyle(
            RadialGradient(
                gradient: Gradient(stops: [
                    .init(color: accent, location: 0),
                    .init(color: accent.opacity(0.38), location: 0.44),
                    .init(color: accent.opacity(0), location: 1)
                ]),
                center: UnitPoint(x: 0.5, y: -0.18),
                startRadius: 0,
                endRadius: cardHeight * 0.98
            )
        )
    }

    /// The pour is now a whisper of species light at the card's top edge rather
    /// than a wash: the scope mark and elevation carry the state, so this only
    /// has to hint that the habitat is lit. Keeping it faint is what lets the
    /// card stay a neutral surface instead of reading as a coloured tile.
    private var strength: Double {
        guard selected else { return 0 }
        let base: Double
        if reduceTransparency {
            base = contrast == .increased
                ? 0.14
                : (colorScheme == .dark ? 0.10 : 0.07)
        } else if contrast == .increased {
            base = 0.18
        } else {
            base = colorScheme == .dark ? 0.14 : 0.09
        }
        return pressed && !reduceMotion ? base + 0.05 : base
    }
}

/// The disc. Species artwork floating inside its habitat: an elevated circle
/// washed in that species' own `kindColor` at all times, so the rail reads as
/// a spectrum of animals instead of a row of identical boxes. When the lamp
/// switches on, the disc rises toward the canopy on a tinted shadow, its rim
/// turns accent, and the iris opens around it like a spotlight aperture.
@available(iOS 15.0, *)
private struct HomeMainKindDisc: View {
    let localImage: UIImage?
    let imageURL: String?
    let cacheKey: String
    let isAllOption: Bool
    let accent: Color
    let accentUIColor: UIColor
    let diameter: CGFloat
    let artworkSide: CGFloat
    let selected: Bool

    @Environment(\.homeMainKindPressed) private var pressed
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        ZStack {
            iris
            disc
            artworkHalo
            artwork
        }
        .frame(width: diameter, height: diameter)
        .scaleEffect(discScale)
        .animation(pressAnimation, value: pressed)
    }

    private var artworkHalo: some View {
        Circle()
            .fill(
                RadialGradient(
                    gradient: Gradient(stops: [
                        .init(color: accent.opacity(colorScheme == .dark ? 0.32 : 0.20), location: 0),
                        .init(color: accent.opacity(colorScheme == .dark ? 0.10 : 0.05), location: 0.55),
                        .init(color: accent.opacity(0), location: 1)
                    ]),
                    center: .center,
                    startRadius: 0,
                    endRadius: artworkSide * 0.82
                )
            )
            .frame(width: artworkSide * 1.5, height: artworkSide * 1.5)
            .opacity(selected ? 0.85 : 0)
            .scaleEffect(selected ? 1.05 : 0.75)
            .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.75), value: selected)
    }

    private var isPressedVisually: Bool {
        pressed && !reduceMotion
    }

    /// Pressing pulls the disc back down from its lifted selected pose, so a
    /// lit habitat still answers the finger physically.
    private var discScale: CGFloat {
        if isPressedVisually { return HomeMainKindHabitat.pressScale }
        return selected ? HomeMainKindHabitat.selectedDiscLift : 1
    }

    private var pressAnimation: Animation? {
        reduceMotion
            ? nil
            : .easeOut(duration: HomeMainKindHabitat.pressDuration)
    }

    /// The artwork-bearing circle, one iris lane inside the allocated frame.
    private var fieldDiameter: CGFloat {
        max(diameter - (HomeMainKindHabitat.irisLane * 2), 24)
    }

    /// The spotlight aperture: an accent ring one lane outside the disc that
    /// exists only while this species holds Home. It stays in the tree at zero
    /// opacity so opening the iris is a fade, never a pop.
    private var iris: some View {
        Circle()
            .strokeBorder(irisColor, lineWidth: irisWidth)
            .frame(width: diameter, height: diameter)
            .opacity(selected ? 1 : 0)
    }

    private var irisColor: Color {
        if contrast == .increased { return accent }
        return accent.opacity(colorScheme == .dark ? 0.9 : 0.75)
    }

    private var irisWidth: CGFloat {
        contrast == .increased
            ? HomeMainKindHabitat.highContrastIrisWidth
            : HomeMainKindHabitat.irisWidth
    }

    private var disc: some View {
        Circle()
            // Elevated rather than raised: in dark mode this is a real step up
            // from the card (21191C over 171214), and in light mode it is a
            // harmless no-op, so the disc never dissolves into the card.
            .fill(Color.ppSurfaceElevated)
            .overlay(wash)
            .overlay(rim)
            .frame(width: fieldDiameter, height: fieldDiameter)
            .shadow(
                color: shadowColor,
                radius: shadowRadius,
                x: 0,
                y: shadowOffsetY
            )
    }

    /// The disc's own rim: a quiet hairline while idle, an accent edge once
    /// the lamp is on. This replaces the retired outer ring, so idle habitats
    /// carry no grey chrome beyond this line.
    private var rim: some View {
        Circle()
            .strokeBorder(rimColor, lineWidth: rimWidth)
    }

    private var rimColor: Color {
        if contrast == .increased {
            return selected ? accent : .ppSurfaceBorder
        }
        if selected {
            return accent.opacity(colorScheme == .dark ? 0.85 : 0.65)
        }
        // Idle habitats previously carried a grey hairline that read as chrome
        // around the artwork. A whisper of the species' own colour finishes the
        // disc instead of outlining it.
        return accent.opacity(colorScheme == .dark ? 0.30 : 0.18)
    }

    private var rimWidth: CGFloat {
        selected
            ? HomeMainKindHabitat.selectedRimWidth
            : HomeMainKindHabitat.idleRimWidth
    }

    @ViewBuilder
    private var wash: some View {
        if reduceTransparency {
            Circle().fill(flatWash)
        } else {
            Circle().fill(washGradient)
        }
    }

    private var washGradient: RadialGradient {
        let alpha = washAlpha
        return RadialGradient(
            gradient: Gradient(stops: [
                .init(color: accent.opacity(alpha), location: 0),
                .init(color: accent.opacity(alpha * 0.46), location: 0.58),
                .init(color: accent.opacity(0), location: 1)
            ]),
            center: UnitPoint(x: 0.5, y: 0.46),
            startRadius: 0,
            endRadius: fieldDiameter * 0.66
        )
    }

    private var flatWash: Color {
        let traits = HomeMainKindHabitat.traits(colorScheme: colorScheme)
        return Color(
            uiColor: HomeMainKindHabitat.blend(
                accentUIColor,
                with: UIColor.ppSurfaceElevated.resolvedColor(with: traits),
                ratio: washAlpha
            )
        )
    }

    /// Selection deepens the wash, but an unselected species keeps a real
    /// share of its own colour. That permanent identity is what the previous
    /// card discarded.
    private var washAlpha: Double {
        if contrast == .increased {
            return selected ? 0.54 : 0.22
        }
        if colorScheme == .dark {
            return selected ? 0.42 : 0.18
        }
        return selected ? 0.32 : 0.13
    }

    /// The lift shadow: neutral and close while idle; tinted with the species'
    /// accent and pushed further down once the disc rises toward the canopy,
    /// so the lift reads physically instead of as a flat scale.
    private var shadowColor: Color {
        guard contrast != .increased else { return .clear }
        if isPressedVisually {
            return .black.opacity(colorScheme == .dark ? 0.12 : 0.05)
        }
        if selected {
            return accent.opacity(colorScheme == .dark ? 0.22 : 0.12)
        }
        return .black.opacity(colorScheme == .dark ? 0.14 : 0.05)
    }

    private var shadowRadius: CGFloat {
        guard contrast != .increased else { return 0 }
        if isPressedVisually { return 2 }
        return selected ? 6 : 4
    }

    private var shadowOffsetY: CGFloat {
        guard contrast != .increased else { return 0 }
        if isPressedVisually { return 1 }
        return selected ? 3 : 2
    }

    @ViewBuilder
    private var artwork: some View {
        Group {
            if isAllOption {
                let allArtworkSide = artworkSide * 0.60
                Image("menugrid")
                    .renderingMode(.template)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .foregroundColor(selected ? accent : .ppTextSecondary)
                    .frame(width: allArtworkSide, height: allArtworkSide)
            } else if let normalizedURL {
                AppRemoteImage(
                    urlString: normalizedURL,
                    cacheKey: cacheKey,
                    displaySize: CGSize(width: artworkSide, height: artworkSide),
                    contentMode: .fit
                ) {
                    placeholderArtwork
                } failurePlaceholder: {
                    placeholderArtwork
                }
                .frame(width: artworkSide, height: artworkSide)
                .scaleEffect(
                    x: layoutDirection == .rightToLeft ? -1 : 1,
                    y: 1
                )
            } else {
                placeholderArtwork
                    .frame(width: artworkSide, height: artworkSide)
                    .scaleEffect(
                        x: layoutDirection == .rightToLeft ? -1 : 1,
                        y: 1
                    )
            }
        }
        .offset(y: selected ? 8 : 0)
        .scaleEffect(selected ? 1.2 : (isPressedVisually ? 0.94 : 1.0))
        .shadow(
            color: selected ? accent.opacity(colorScheme == .dark ? 0.35 : 0.20) : .clear,
            radius: selected ? 5 : 0,
            x: 0,
            y: 1
        )
        .animation(
            reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.72),
            value: selected
        )
    }

    @ViewBuilder
    private var placeholderArtwork: some View {
        if let localImage {
            Image(uiImage: localImage)
                .resizable()
                .aspectRatio(contentMode: .fit)
        } else {
            Image(systemName: "pawprint.fill")
                .font(.system(size: artworkSide * 0.72, weight: .semibold))
                .foregroundColor(accent)
        }
    }

    private var normalizedURL: String? {
        guard let imageURL else { return nil }
        let trimmed = imageURL.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

/// iOS 16 restored the Large Content Viewer for custom SwiftUI controls, which
/// the retired UIKit cell provided through `showsLargeContentViewer`.
@available(iOS 15.0, *)
private struct HomeMainKindLargeContentViewer: ViewModifier {
    let title: String
    let symbolName: String

    func body(content: Content) -> some View {
        Group {
            if #available(iOS 16.0, *) {
                content.accessibilityShowsLargeContentViewer {
                    if symbolName == "menugrid" {
                        Label {
                            Text(title)
                        } icon: {
                            Image("menugrid")
                        }
                    } else {
                        Label(title, systemImage: symbolName)
                    }
                }
            } else {
                content
            }
        }
    }
}

/// The production MainKind habitat used by `HomeCategoryRail`.
///
/// Selection is committed on touch-up with no artificial delay: scoping Home is
/// the dominant action on this screen and must not wait on presentation. The
/// selection haptic and the route stay owned by `HomeStore.selectCategory`.
@available(iOS 15.0, *)
private struct HomeMainKindHabitatCell: View {
    let category: HomeCategoryModel?
    let selected: Bool
    let size: CGSize
    let onSelect: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.homeMainKindPressed) private var pressed

    var body: some View {
        Button(action: onSelect) {
            habitat
        }
        .buttonStyle(HomeMainKindHabitatButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isButton)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(accessibilityIdentifier)
        .modifier(
            HomeMainKindLargeContentViewer(
                title: title,
                symbolName: isAllOption
                    ? "menugrid"
                    : HomeCategoryModel.indicatorSymbol(for: category)
            )
        )
    }

    private var habitat: some View {
        VStack(spacing: 0) {
            Spacer(minLength: PPSpace.xs)

            ZStack(alignment: .bottom) {
                HomeMainKindDisc(
                    localImage: category?.localImage,
                    imageURL: category?.imageURL,
                    cacheKey: cacheKey,
                    isAllOption: isAllOption,
                    accent: Color(uiColor: accentUIColor),
                    accentUIColor: accentUIColor,
                    diameter: geometry.discDiameter,
                    artworkSide: geometry.artworkSide,
                    selected: selected
                )

                HomeMainKindSemiCirclePlate(
                    diameter: geometry.discDiameter,
                    accent: Color(uiColor: accentUIColor),
                    selected: selected
                )
                .offset(y: 8)
            }

            Spacer(minLength: PPSpace.xs)

            // Bottom-anchored footer (line above name + category name)
            VStack(spacing: 4) {
                HomeMainKindGround(
                    discDiameter: geometry.discDiameter,
                    selected: selected,
                    accent: Color(uiColor: accentUIColor)
                )

                Text(title)
                    .font(titleFont)
                    .foregroundColor(selected ? .ppTextPrimary : .ppTextSecondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(geometry.titleLineLimit)
                    .minimumScaleFactor(0.78)
                    .padding(.horizontal, PPSpace.sm)
                    .frame(maxWidth: .infinity)
            }
            .padding(.bottom, 4)
        }
        .frame(width: size.width, height: size.height)
        .background(card)
        .overlay(alignment: .topTrailing) {
            HomeMainKindScopeMark(category: category, selected: selected)
                .padding(HomeMainKindHabitat.scopeMarkInset)
        }
        .overlay(alignment: .bottom) {
            Capsule()
                .fill(Color(uiColor: accentUIColor))
                .frame(width: 38, height: 3.6)
                .offset(y: 8)
                .opacity(selected ? 1 : 0)
                .scaleEffect(selected ? 1 : 0.72)
                .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.75), value: selected)
        }
        .contentShape(Rectangle())
        .scaleEffect(selected ? HomeMainKindHabitat.selectedCardLift : 1)
        .animation(settleAnimation, value: selected)
    }

    /// The habitat card: a neutral surface in every state. Selection is carried
    /// by the brand scope mark, a genuine step up in elevation, the accent
    /// aperture around the disc, the raised shelf, and caption weight — not by
    /// tinting the card. A quiet hairline keeps every tile crisp against the
    /// warm Home canvas; increased contrast promotes it to a real border.
    private var card: some View {
        RoundedRectangle(
            cornerRadius: HomeMainKindHabitat.cardRadius,
            style: .continuous
        )
        .fill(
            Color(
                uiColor: HomeMainKindHabitat.cardSurface(
                    traits: HomeMainKindHabitat.traits(
                        colorScheme: colorScheme
                    )
                )
            )
        )
        .overlay(canopy)
        .overlay(cardHairline)
        .shadow(
            color: cardShadowColor,
            radius: cardShadowRadius,
            x: 0,
            y: cardShadowOffsetY
        )
    }

    /// The lamp, layered between the card surface and the hairline so the
    /// pour always stays inside the card's silhouette.
    private var canopy: some View {
        HomeMainKindCanopy(
            accent: Color(uiColor: accentUIColor),
            selected: selected,
            pressed: pressed,
            cardHeight: max(size.height, 1),
            cardRadius: HomeMainKindHabitat.cardRadius
        )
    }

    @ViewBuilder
    private var cardHairline: some View {
        if contrast == .increased {
            RoundedRectangle(
                cornerRadius: HomeMainKindHabitat.cardRadius,
                style: .continuous
            )
            .strokeBorder(
                selected
                    ? Color(uiColor: accentUIColor)
                    : Color.ppSurfaceBorder,
                lineWidth: selected ? 2 : 1
            )
        } else {
            // Idle tiles previously had no edge at all and dissolved into the
            // warm canvas; a lit tile keeps a whisper of its species colour so
            // identity survives without the card reading as an outlined box.
            RoundedRectangle(
                cornerRadius: HomeMainKindHabitat.cardRadius,
                style: .continuous
            )
            .strokeBorder(
                selected
                    ? Color(uiColor: accentUIColor).opacity(
                        colorScheme == .dark ? 0.42 : 0.30
                    )
                    : Color.ppSurfaceBorder.opacity(
                        colorScheme == .dark ? 0.55 : 0.30
                    ),
                lineWidth: selected ? 1 : 0.5
            )
        }
    }

    /// Elevation is the physical half of the selection signal, so it stays
    /// neutral: a wider, deeper drop that lifts the lit tile off the rail. The
    /// accent-tinted card shadow was retired with the accent card wash, since
    /// together they smeared the species colour across the whole tile.
    private var cardShadowColor: Color {
        guard contrast != .increased else { return .clear }
        if selected {
            return .black.opacity(colorScheme == .dark ? 0.30 : 0.11)
        }
        return .black.opacity(colorScheme == .dark ? 0.18 : 0.05)
    }

    private var cardShadowRadius: CGFloat {
        guard contrast != .increased else { return 0 }
        return selected ? 18 : 10
    }

    private var cardShadowOffsetY: CGFloat {
        guard contrast != .increased else { return 0 }
        return selected ? 10 : 5
    }

    /// One animation owner for the whole selection change: the lamp fades in,
    /// the iris opens, the disc lifts, the ground rises with its glow, and the
    /// caption gains weight together. Reduce Motion keeps every one of those
    /// state changes and drops only the interpolation.
    private var settleAnimation: Animation? {
        reduceMotion
            ? nil
            : .spring(
                response: HomeMainKindHabitat.settleResponse,
                dampingFraction: HomeMainKindHabitat.settleDamping,
                blendDuration: 0.05
            )
    }

    private var geometry: HomeMainKindHabitatGeometry {
        HomeMainKindHabitatGeometry(
            size: size,
            isAccessibilitySize: dynamicTypeSize.isAccessibilitySize,
            isAllOption: isAllOption
        )
    }

    private var isAllOption: Bool {
        category == nil
    }

    private var title: String {
        guard let category else {
            return HomeModelAdapter.localized("all", fallback: "all")
        }
        return category.title
    }

    private var cacheKey: String {
        "home-main-kind|\(category?.id ?? "all")"
    }

    private var accessibilityIdentifier: String {
        guard let category else { return "home.mainKinds.all" }
        return "home.mainKinds.\(HomeModelAdapter.mainKindID(category.raw))"
    }

    private var accentUIColor: UIColor {
        let candidate = category?.accent ?? UIColor.ppPrimary
        return HomeMainKindHabitat.resolvedAccent(
            candidate,
            traits: HomeMainKindHabitat.traits(colorScheme: colorScheme),
            highContrast: contrast == .increased
        )
    }

    private var titleFont: Font {
        let name = selected ? "Beiruti-Bold" : "Beiruti-Medium"
        let base = UIFont(name: name, size: 15)
            ?? UIFont.systemFont(
                ofSize: 15,
                weight: selected ? .bold : .semibold
            )
        // The 24pt ceiling is carried over from the retired UIKit cell: past it
        // the caption stops scaling and the tile stays composed at AX5.
        let scaled = UIFontMetrics(forTextStyle: .subheadline).scaledFont(
            for: base,
            maximumPointSize: 24
        )
        return Font(scaled as CTFont)
    }
}

/// The scope mark: the state half of the selection signal.
///
/// Every species turns Home's scope on with the same `ppPrimary` mark, so the
/// meaning "this filter is active" is one constant, brand-owned symbol while
/// the species accent stays reserved for identity. It is an overlay on the card
/// corner, so switching species never reflows the rail, and it is hidden from
/// assistive technology because the cell already carries `.isSelected`.
@available(iOS 15.0, *)
private struct HomeMainKindScopeMark: View {
    let category: HomeCategoryModel?
    let selected: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Circle()
            .fill(Color.ppPrimary)
            .overlay(ring)
            .overlay(glyph)
            .frame(
                width: HomeMainKindHabitat.scopeMarkDiameter,
                height: HomeMainKindHabitat.scopeMarkDiameter
            )
            .shadow(color: shadowColor, radius: 4, x: 0, y: 2)
            // Kept in the tree at zero opacity so the mark fades and springs in
            // under the cell's single settle animation instead of popping.
            .opacity(selected ? 1 : 0)
            .scaleEffect(selected ? 1 : 0.35)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// A ring in the card surface colour cuts the mark out of the tile, so the
    /// crimson never touches the species artwork or the card edge directly.
    private var ring: some View {
        Circle().strokeBorder(
            Color.ppSurfaceRaised,
            lineWidth: HomeMainKindHabitat.scopeMarkRingWidth
        )
    }

    /// White is the only foreground that holds AA contrast on `ppPrimary` in
    /// both appearances; the palette exposes no on-primary token.
    private var glyph: some View {
        let symbol = HomeCategoryModel.indicatorSymbol(for: category)
        return Image(systemName: symbol)
            .font(
                .system(
                    size: HomeMainKindHabitat.scopeMarkDiameter
                        * HomeMainKindHabitat.scopeMarkGlyphScale,
                    weight: .semibold
                )
            )
            .foregroundColor(.white)
    }

    private var shadowColor: Color {
        guard contrast != .increased else { return .clear }
        return .black.opacity(colorScheme == .dark ? 0.34 : 0.16)
    }
}

/// V2 is the active renderer; HomeStore remains the only selection/route owner.
/// The legacy bridge below is retained for a narrow source-level rollback.
private struct HomeMainKindCellV2Representable: UIViewRepresentable {
    let category: HomeCategoryModel?
    let selected: Bool
    let size: CGSize
    let allPreviewKinds: [NSObject]
    let onSelect: () -> Void

    func makeUIView(context: Context) -> MainKindsCellV2 {
        MainKindsCellV2(frame: CGRect(origin: .zero, size: size))
    }

    func updateUIView(_ cell: MainKindsCellV2, context: Context) {
        if cell.bounds.size != size {
            cell.bounds = CGRect(origin: .zero, size: size)
        }
        cell.configure(
            withMainKind: category?.raw,
            isAll: category == nil,
            selected: selected,
            restoredSelectionAppearance: false
        )
        if category == nil {
            cell.configureAllPreview(withMainKinds: allPreviewKinds)
        }
        cell.onSelect = { _, _ in onSelect() }
    }

    static func dismantleUIView(_ cell: MainKindsCellV2, coordinator: Void) {
        cell.prepareForReuse()
    }
}

/// Original UIKit bridge retained for source-level rollback.
///
/// `HomeCategoryRail.categoryCell` now mounts the V2 adapter above.
/// This adapter and `HomeMainKindHabitatCell` remain available as a narrow
/// rollback seam; selection, persistence, routing, and haptics stay owned by
/// `HomeStore`. The UIKit cell releases this callback only after its bounded
/// press release finishes, so navigation ordering has one explicit owner.
private struct HomeMainKindCellRepresentable: UIViewRepresentable {
    let category: HomeCategoryModel?
    let selected: Bool
    let size: CGSize
    let allPreviewKinds: [NSObject]
    let onSelect: () -> Void

    func makeUIView(context: Context) -> PPMainKindsCell {
        PPMainKindsCell(
            frame: CGRect(origin: .zero, size: size)
        )
    }

    func updateUIView(_ cell: PPMainKindsCell, context: Context) {
        if cell.bounds.size != size {
            cell.bounds = CGRect(origin: .zero, size: size)
        }
        cell.configure(
            withMainKind: category?.raw,
            isAll: category == nil,
            selected: selected,
            restoredSelectionAppearance: false
        )
        if category == nil {
            cell.configureAllPreview(withMainKinds: allPreviewKinds)
        }
        cell.onSelect = { _, _ in
            onSelect()
        }
    }

    static func dismantleUIView(_ cell: PPMainKindsCell, coordinator: Void) {
        cell.onSelect = nil
    }
}

@available(iOS 15.0, *)
struct HomeOrderCard: View {
    let order: HomeOrderModel
    let onTap: () -> Void

    @Environment(\.homeVerticalScrollActive) private var verticalScrollActive
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(
            alignment: .leading,
            spacing: PPHomeSectionHeaderMetrics.contentSpacing
        ) {
            PPHomeSectionHeading(
                title: currentOrderTitle,
                subtitle: order.reference
            )

            Button(action: onTap) {
                VStack(alignment: .leading, spacing: PPSpace.md) {
                    if dynamicTypeSize.isAccessibilitySize {
                        accessibilityStatusHeader
                    } else {
                        compactStatusHeader
                    }

                    orderSummary
                    statusJourney
                }
                .padding(PPSpace.base)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background {
                    cardShape.fill(Color.ppSurfaceElevated)
                }
                .overlay {
                    HomeLiquidSectionBorder(shape: cardShape)
                }
                .clipShape(cardShape)
                .contentShape(cardShape)

            }
            .buttonStyle(HomeCardPressStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityOrderLabel)
            .accessibilityHint(
                HomeModelAdapter.localized(
                    "home_pulse_order_details_a11y",
                    fallback: "Opens order details"
                )
            )
        }
    }

    private var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: PPCorner.hero, style: .continuous)
    }

    private var compactStatusHeader: some View {
        HStack(alignment: .center, spacing: PPSpace.md) {
            statusGlyph
            statusCopy
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(1)
            disclosureIndicator
        }
    }

    private var accessibilityStatusHeader: some View {
        VStack(alignment: .leading, spacing: PPSpace.md) {
            HStack(alignment: .center, spacing: PPSpace.md) {
                statusGlyph
                Spacer(minLength: PPSpace.sm)
                disclosureIndicator
            }

            statusCopy
        }
    }

    private var statusCopy: some View {
        VStack(alignment: .leading, spacing: PPSpace.xs) {
            Text(order.statusTitle)
                .font(HomeFont.bold(20))
                .foregroundStyle(Color.homeTextPrimary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)

            Text(order.statusHint)
                .font(HomeFont.subheadline())
                .foregroundStyle(Color.homeTextSecondary)
                .multilineTextAlignment(.leading)
                .lineLimit(dynamicTypeSize.isAccessibilitySize || order.includesReview ? nil : 2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var statusJourney: some View {
        PPOrderLivingHandoffRail(
            statusKey: order.statusKey,
            statusTitle: order.statusTitle,
            statusHint: order.statusHint,
            fallbackStatusSymbol: statusSymbolName,
            accent: statusAccent,
            isRightToLeft: Language.isRTL(),
            presentation: .compact,
            showsFooter: false,
            animatesContinuously: !verticalScrollActive,
            titleForStep: { key, fallback in
                Self.localizedStepTitle(for: key, fallback: fallback)
            }
        )
        .id(order.id)
    }


    private static let canonicalJourneyStepKeys = [
        "pending",
        "preparing_for_shipment",
        "ready_for_delivery",
        "delivery_partner_assigned",
        "on_the_way",
        "delivered",
        "completed"
    ]

    private var nextStepTitle: String? {
        let normalized = order.statusKey
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: " ", with: "_")
            .replacingOccurrences(of: "-", with: "_")
        guard let idx = Self.canonicalJourneyStepKeys.firstIndex(of: normalized),
              idx < Self.canonicalJourneyStepKeys.count - 1 else {
            return nil
        }
        let nextKey = Self.canonicalJourneyStepKeys[idx + 1]
        let fallback: String
        switch nextKey {
        case "preparing_for_shipment": fallback = "Preparing"
        case "ready_for_delivery": fallback = "Ready"
        case "delivery_partner_assigned": fallback = "Partner assigned"
        case "on_the_way": fallback = "On the way"
        case "delivered": fallback = "Delivered"
        case "completed": fallback = "Completed"
        default: fallback = ""
        }
        return Self.localizedStepTitle(for: nextKey, fallback: fallback)
    }

    @ViewBuilder
    private var orderSummary: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: PPSpace.sm) {
                HStack(spacing: PPSpace.md) {
                    if !order.amount.isEmpty {
                        amountLabel
                        separatorLine
                    }
                    itemCountLabel
                }
                if let nextStepTitle {
                    nextStatusLabel(nextStepTitle)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, PPSpace.md)
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(statusBorder.opacity(0.60))
                    .frame(height: 1)
                    .accessibilityHidden(true)
            }
        } else {
            HStack(alignment: .center, spacing: PPSpace.md) {
                if !order.amount.isEmpty {
                    amountLabel

                    separatorLine
                }

                itemCountLabel

                Spacer(minLength: PPSpace.sm)

                if let nextStepTitle {
                    nextStatusLabel(nextStepTitle)
                }
            }
            .padding(.top, PPSpace.md)
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(statusBorder.opacity(0.60))
                    .frame(height: 1)
                    .accessibilityHidden(true)
            }
        }
    }

    private func nextStatusLabel(_ title: String) -> some View {
        HStack(spacing: 5) {
            Text(title)
                .font(HomeFont.bold(13))
                .foregroundStyle(statusAccent)
                .lineLimit(1)
                .minimumScaleFactor(0.80)

            Image(systemName: Language.isRTL() ? "arrow.left" : "arrow.forward")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(statusAccent)
                .accessibilityHidden(true)
        }
    }

    private var separatorLine: some View {
        Rectangle()
            .fill(statusBorder.opacity(0.70))
            .frame(width: 1, height: 18)
            .accessibilityHidden(true)
    }

    private var amountLabel: some View {
        HStack(spacing: PPSpace.sm) {
            Image(systemName: "banknote.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(statusAccent)
                .accessibilityHidden(true)

            Text(order.amount)
                .font(HomeFont.bold(16))
                .foregroundStyle(Color.homeTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var itemCountLabel: some View {
        HStack(spacing: PPSpace.sm) {
            Image(systemName: "shippingbox.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(statusAccent)
                .accessibilityHidden(true)

            Text(
                itemCountText
            )
            .font(HomeFont.footnote())
            .foregroundStyle(Color.homeTextSecondary)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var statusGlyph: some View {
        ZStack {
            Circle()
                .fill(statusGlyphFill)

            statusSymbol
                .foregroundStyle(statusGlyphForeground)
                .frame(width: 23, height: 23)
        }
        .frame(width: 50, height: 50)
        .overlay {
            Circle().stroke(
                statusGlyphBorder,
                lineWidth: contrast == .increased ? 1.5 : 1
            )
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var statusSymbol: some View {
        if UIImage(systemName: statusSymbolName) != nil {
            Image(systemName: statusSymbolName)
                .resizable()
                .scaledToFit()
        } else if UIImage(named: statusSymbolName) != nil {
            Image(statusSymbolName)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
        } else if UIImage(systemName: order.symbol) != nil {
            Image(systemName: order.symbol)
                .resizable()
                .scaledToFit()
        } else {
            Image(systemName: "shippingbox.fill")
                .resizable()
                .scaledToFit()
        }
    }

    private var disclosureIndicator: some View {
        Image(systemName: "chevron.forward")
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(disclosureColor)
            .flipsForRightToLeftLayoutDirection(true)
            .frame(width: 42, height: 42)
            .accessibilityHidden(true)
    }

    private var resolvedProgress: Double {
        min(max(order.progress, 0), 1)
    }

    private var currentOrderTitle: String {
        HomeModelAdapter.localized(
            "home_pulse_current_order_title",
            fallback: "Current order"
        )
    }

    private var itemCountText: String {
        String(
            format: HomeModelAdapter.localized(
                "home_pulse_order_items",
                fallback: "%d items"
            ),
            order.itemCount
        )
    }

    private var accessibilityOrderLabel: String {
        var components = [
            currentOrderTitle,
            order.reference,
            order.statusTitle,
            order.statusHint,
        ]
        if !order.amount.isEmpty {
            components.append(order.amount)
        }
        components.append(itemCountText)
        return components
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
    }

    private var statusTraits: UITraitCollection {
        UITraitCollection(
            userInterfaceStyle: colorScheme == .dark ? .dark : .light
        )
    }

    private var statusAccentUIColor: UIColor {
        // PPOrderStatusAppearance remains the single visual-status authority.
        PPOrderStatusAccentColorForKey(order.statusKey)
    }

    private var statusAccent: Color {
        Color(uiColor: statusAccentUIColor)
    }

    private var statusContrastingForeground: Color {
        Color(uiColor: PPOrderStatusContrastingForegroundColor(
            statusAccentUIColor,
            statusTraits
        ))
    }

    private var statusGlyphForeground: Color {
        contrast == .increased
            ? statusContrastingForeground
            : statusAccent
    }

    private var statusGlyphFill: Color {
        contrast == .increased ? statusAccent : statusStrongSurface
    }

    private var statusGlyphBorder: Color {
        contrast == .increased
            ? statusContrastingForeground.opacity(0.72)
            : statusBorder
    }

    private var disclosureColor: Color {
        contrast == .increased ? Color.homeTextPrimary : statusAccent
    }

    private var journeyTrackColor: Color {
        contrast == .increased
            ? Color.homeTextPrimary.opacity(colorScheme == .dark ? 0.48 : 0.34)
            : statusBorder
    }

    private var statusSurface: Color {
        Color(uiColor: PPOrderStatusSurfaceColorForAccent(
            statusAccentUIColor,
            statusTraits
        ))
    }

    private var statusStrongSurface: Color {
        Color(uiColor: PPOrderStatusStrongSurfaceColorForAccent(
            statusAccentUIColor,
            statusTraits
        ))
    }

    private var statusBorder: Color {
        Color(uiColor: PPOrderStatusBorderColorForAccent(
            statusAccentUIColor,
            statusTraits
        ))
    }

    private var statusSymbolName: String {
        PPOrderStatusSymbolNameForKey(order.statusKey)
    }

    private static func localizedStepTitle(for key: String, fallback: String) -> String {
        switch key {
        case "pending":
            return HomeModelAdapter.localized("order_placed_title", fallback: fallback)
        case "preparing_for_shipment":
            return HomeModelAdapter.localized("Preparing for Shipment", fallback: fallback)
        case "ready_for_delivery":
            return HomeModelAdapter.localized("Ready for Delivery", fallback: fallback)
        case "delivery_partner_assigned":
            return HomeModelAdapter.localized("Delivery Partner Assigned", fallback: fallback)
        case "on_the_way":
            return HomeModelAdapter.localized("On the Way", fallback: fallback)
        case "delivered":
            return HomeModelAdapter.localized("Delivered", fallback: fallback)
        case "completed":
            return HomeModelAdapter.localized("Completed", fallback: fallback)
        default:
            return HomeModelAdapter.localized(key, fallback: fallback)
        }
    }
}

@available(iOS 15.0, *)
struct HomeFeedSection: View {
    let section: HomeSectionModel
    let store: HomeStore
    let entrancePresented: Bool
    let catalogOnly: Bool

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.homeShelfViewportWidth) private var viewportWidth
    @State private var productInformationRegions: [HomeProductInformationRegion: CGFloat] = [:]

    private var cardSizing = HomeUniversalCardSizing()

    init(section: HomeSectionModel, store: HomeStore, entrancePresented: Bool, catalogOnly: Bool = false) {
        self.catalogOnly = catalogOnly
        self.section = section
        self.store = store
        self.entrancePresented = entrancePresented
    }

    private var isAdsSection: Bool {
        if section.kind == .advertisements || section.kind == .nearbyAdvertisements {
            return true
        }
        if section.rawConfigSectionID == HomeLegacySectionID.suggestionAds.rawValue ||
           section.rawConfigSectionID == HomeLegacySectionID.adsNearby.rawValue {
            return true
        }
        if case let .content(cards) = section.state, let first = cards.first {
            return first.kind == .advertisement ||
                   first.context == .forAds ||
                   first.context == .forHomeAds
        }
        return false
    }

    private var isServiceSection: Bool {
        if section.kind == .services {
            return true
        }
        if section.kind == .recommendations {
            if case let .content(cards) = section.state {
                return cards.contains { $0.kind == .service || $0.context == .forServices }
            }
        }
        if case let .content(cards) = section.state, let first = cards.first {
            return first.kind == .service || first.context == .forServices
        }
        return false
    }

    private var shelfWidth: CGFloat {
        let viewport = viewportWidth
        let baseWidth = HomeCarouselMetrics.cardWidth(
            viewport: viewport,
            accessibility: dynamicTypeSize.isAccessibilitySize
        )
        // Widen only the Discover Services rail, including its loading cards.
        guard section.kind == .services, !dynamicTypeSize.isAccessibilitySize else {
            return baseWidth
        }
        return min(max(1, viewport - HomeCarouselMetrics.inset * 2), baseWidth + 32)
    }

    private var emptySummary: String {
        if section.kind == .nearbyAdvertisements {
            return HomeModelAdapter.localized("home_empty_nearby", fallback: "No listings in this area yet")
        }
        if let category = store.homeCategoryName {
            return String(format: HomeModelAdapter.localized("home_empty_category", fallback: "No matches for %@ yet"), category)
        }
        return HomeModelAdapter.localized("home_empty_section", fallback: "No matches here yet")
    }

    /// A directory is still useful after another row showed the same items.
    /// A real empty result, missing location and a failed request have different actions.
    private func directoryLink(title: String?, summary: String?, action: String) -> some View {
        Button { store.seeAll(section.kind) } label: {
            HStack(spacing: PPSpace.sm) {
                VStack(alignment: .leading, spacing: PPSpace.xs) {
                    if let title {
                        Text(verbatim: title)
                            .font(HomeFont.bold(17))
                            .foregroundStyle(Color.ppTextPrimary)
                    }
                    if let summary {
                        Text(verbatim: summary)
                            .font(HomeFont.subheadline())
                            .foregroundStyle(Color.ppTextSecondary)
                    }
                    Text(verbatim: action)
                        .font(HomeFont.semiBold(16))
                        .foregroundStyle(Color.ppAccentText)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.ppAccentText)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, PPSpace.base)
            .padding(.vertical, PPSpace.md)
            .frame(maxWidth: .infinity, minHeight: HomeVisualTokens.minimumTouchTarget, alignment: .leading)
            .background(Color.homeSurface, in: RoundedRectangle(cornerRadius: PPCorner.card))
            .contentShape(Rectangle())
        }
        .buttonStyle(HomeCardPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("home.directory.\(section.id)")
        .padding(.horizontal, HomeCarouselMetrics.inset)
    }

    var body: some View {
        shelfBody.onAppear {
            store.prepareNextProducts(after: section.id, largeText: dynamicTypeSize.isAccessibilitySize)
        }
    }

    @ViewBuilder
    private var shelfBody: some View {
        switch section.state {
        case .alreadyShown:
            directoryLink(title: nil, summary: nil, action: store.directoryTitle(for: section.kind))
        case let .empty(title, message, actionTitle):
            if catalogOnly {
                directoryLink(title: nil, summary: nil, action: store.directoryTitle(for: section.kind))
            } else if let actionTitle {
                directoryLink(title: title, summary: message, action: actionTitle)
            } else {
                directoryLink(title: section.title, summary: emptySummary, action: store.directoryTitle(for: section.kind))
            }
        default:
            standardShelf
        }
    }

    private var standardShelf: some View {
        VStack(
            alignment: .leading,
            spacing: PPHomeSectionHeaderMetrics.contentSpacing
        ) {
            PPHomeSectionHeading(
                title: section.title,
                subtitle: section.subtitle,
                actionTitle: section.seeAllTitle,
                action: section.seeAllTitle == nil
                    ? nil
                    : { store.seeAll(section.kind) }
            )
            .padding(.horizontal, HomeCarouselMetrics.inset)

            if section.showsRetryWithContent {
                Button { store.retry(section: section.kind) } label: {
                    Label(HomeModelAdapter.localized("home_shelf_retry_partial", fallback: "Retry section update"),
                          systemImage: "arrow.clockwise")
                        .font(HomeFont.callout()).foregroundStyle(Color.ppAccentText)
                        .frame(minHeight: HomeVisualTokens.minimumTouchTarget)
                }
                .buttonStyle(HomeCardPressStyle())
                .padding(.horizontal, HomeCarouselMetrics.inset)
            }

            switch section.state {
            case .loading:
                HomeCardSkeletonRail(
                    cardWidth: shelfWidth,
                    cardHeight: cardSizing.height(isAdvertisement: isAdsSection, isService: isServiceSection)
                )
            case let .content(cards) where cards.isEmpty:
                EmptyView()
            case let .content(cards):
                ScrollView(.horizontal, showsIndicators: false) {
                    // The repository bounds each preview. Measuring this one set in place
                    // keeps the page below it steady when a longer card scrolls into view.
                    HStack(alignment: .top, spacing: HomeCarouselMetrics.gap) {
                        railCards(cards, width: shelfWidth)
                    }
                    .homeShelfTargets()
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, HomeCarouselMetrics.inset)
                    .padding(.vertical, PPSpace.xs)
                }
                .contentMarginsCompat()
                .modifier(HomeShelfPosition(
                    ids: cards.map(\.shelfID),
                    restored: store.shelfPositions[section.id],
                    remember: { [generation = store.shelfGeneration] item in
                        store.rememberShelf(section.id, item: item, generation: generation)
                    }
                ))
                .id("home-shelf-\(section.id)-\(store.shelfGeneration)")
                .environment(\.homeProductInformationRegions, productInformationRegions)
                .onPreferenceChange(HomeProductInformationRegionsKey.self) { heights in
                    let measured = heights.filter { $0.value.isFinite && $0.value > 0 }.mapValues { ceil($0) }
                    if productInformationRegions != measured {
                        var transaction = Transaction(animation: nil)
                        transaction.disablesAnimations = true
                        withTransaction(transaction) {
                            productInformationRegions = measured
                        }
                    }
                }
            case .alreadyShown, .empty:
                EmptyView() // Directory presentation is handled above.
            case let .failed(title, message, retryTitle):
                HomeInlineState(
                    symbol: "arrow.clockwise.circle",
                    title: title,
                    message: message,
                    actionTitle: retryTitle,
                    action: { store.retry(section: section.kind) }
                )
                .padding(.horizontal, HomeCarouselMetrics.inset)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func railCards(_ cards: [HomeCardModel], width: CGFloat) -> some View {
        ForEach(Array(cards.enumerated()), id: \.element.shelfID) { ordinal, card in
            HomeUniversalCard(
                card: card,
                delegate: store.router.universalCardDelegate,
                onTap: { store.tapCard(card) },
                onQuantityChange: { store.setQuantity($0, for: card) },
                entrancePresented: entrancePresented,
                entranceOrdinal: ordinal
            )
            .environment(\.isHomeDiscoverServicesShelf, section.kind == .services)
            .environment(\.homeDiscoverServiceCardWidth,
                         section.kind == .services ? width : nil)
            .frame(width: width)
            .id(card.shelfID)
        }
    }

}

private extension View {
    @ViewBuilder
    func homeShelfTargets() -> some View {
        if #available(iOS 17.0, *) {
            self.scrollTargetLayout()
        } else {
            self
        }
    }
}

/// Track a product, never the pixel distance from the left. The native
/// horizontal scroll view still owns direction, inertia and accessibility.
private struct HomeShelfPosition: ViewModifier {
    let ids: [String]
    let remember: (String) -> Void
    @State private var visibleID: String?

    init(ids: [String], restored: String?, remember: @escaping (String) -> Void) {
        self.ids = ids
        self.remember = remember
        _visibleID = State(initialValue: restored.flatMap { ids.contains($0) ? $0 : nil })
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 17.0, *) {
            content
                .scrollPosition(id: $visibleID)
                .onChange(of: visibleID) { _, item in
                    if let item { remember(item) }
                }
                .onChange(of: ids) { _, current in
                    if let item = visibleID, !current.contains(item) {
                        visibleID = current.first
                    }
                }
        } else {
            content
        }
    }
}

private struct HomeShelfViewportWidthKey: EnvironmentKey {
    static let defaultValue: CGFloat = 390
}

extension EnvironmentValues {
    var homeShelfViewportWidth: CGFloat {
        get { self[HomeShelfViewportWidthKey.self] }
        set { self[HomeShelfViewportWidthKey.self] = newValue }
    }
}

struct HomeSectionHeader: View {
    let title: String
    let subtitle: String?
    let actionTitle: String?
    let action: (() -> Void)?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: PPSpace.md) {
            VStack(alignment: .leading, spacing: PPSpace.xs) {
                Text(title)
                    .font(HomeFont.title2())
                    .foregroundStyle(Color.ppTextPrimary)
                    .multilineTextAlignment(.leading)
                    .accessibilityAddTraits(.isHeader)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(HomeFont.subheadline())
                        .foregroundStyle(Color.ppTextSecondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(HomeFont.bold(14))
                    .foregroundStyle(Color.ppPrimary)
                    .frame(minHeight: 44)
            }
        }
    }
}

struct HomeStatusBanner: View {
    let state: HomeViewState
    let retry: () -> Void

    var body: some View {
        if state.connectivity == .offline {
            banner(
                symbol: "wifi.slash",
                title: state.hasStaleContent
                    ? HomeModelAdapter.localized(
                        "home_pulse_offline_stale",
                        fallback: "Offline — showing saved content"
                    )
                    : HomeModelAdapter.localized(
                        "home_pulse_offline",
                        fallback: "You are offline"
                    ),
                tint: .ppWarning,
                actionTitle: HomeModelAdapter.localized(
                    "Retry",
                    fallback: "Retry"
                ),
                action: retry
            )
        } else if state.isUserLoggedIn,
                  case .partial = state.phase {
            banner(
                symbol: "exclamationmark.circle",
                title: HomeModelAdapter.localized(
                    "home_pulse_partial",
                    fallback: "Some sections could not update"
                ),
                tint: .ppWarning,
                actionTitle: HomeModelAdapter.localized(
                    "Retry",
                    fallback: "Retry"
                ),
                action: retry
            )
        } else if case .refreshing = state.phase {
            banner(
                symbol: "arrow.clockwise",
                title: HomeModelAdapter.localized(
                    "home_pulse_refreshing",
                    fallback: "Refreshing Home"
                ),
                tint: .ppInfo,
                actionTitle: nil,
                action: nil
            )
        }
    }

    private func banner(
        symbol: String,
        title: String,
        tint: Color,
        actionTitle: String?,
        action: (() -> Void)?
    ) -> some View {
        HStack(spacing: PPSpace.sm) {
            Image(systemName: symbol)
                .foregroundStyle(tint)
            Text(title)
                .font(HomeFont.footnote())
                .foregroundStyle(Color.ppTextPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(HomeFont.bold(13))
                    .foregroundStyle(Color.ppPrimary)
                    .frame(minHeight: 44)
            }
        }
        .padding(.horizontal, PPSpace.md)
        .background(tint.opacity(0.1), in: Capsule())
        .overlay(Capsule().stroke(tint.opacity(0.28), lineWidth: 0.7))
    }
}

struct HomeInlineState: View {
    let symbol: String
    let title: String
    let message: String
    let actionTitle: String?
    let action: (() -> Void)?

    var body: some View {
        VStack(spacing: PPSpace.sm) {
            Image(systemName: symbol)
                .font(.system(size: 25, weight: .semibold))
                .foregroundStyle(Color.ppPrimary)
                .frame(width: 50, height: 50)
                .background(Color.ppSoftRose, in: Circle())
            Text(title)
                .font(HomeFont.headline())
                .foregroundStyle(Color.ppTextPrimary)
                .multilineTextAlignment(.center)
            Text(message)
                .font(HomeFont.subheadline())
                .foregroundStyle(Color.ppTextSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(HomeFont.bold(14))
                    .foregroundStyle(Color.white)
                    .frame(minHeight: 46)
                    .padding(.horizontal, PPSpace.base)
                    .background(Color.ppPrimary, in: Capsule())
            }
        }
        .frame(maxWidth: .infinity)
        .padding(PPSpace.lg)
        .background(Color.ppSurfaceRaised)
        .clipShape(
            RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous)
                .stroke(Color.ppBorder, lineWidth: 0.7)
        }
    }
}

private struct HomeCardSkeletonRail: View {
    private static let skeletonIDs = [
        "home-card-skeleton-1",
        "home-card-skeleton-2",
        "home-card-skeleton-3",
        "home-card-skeleton-4",
    ]

    let cardWidth: CGFloat
    var cardHeight: CGFloat = HomeVisualTokens.universalCardHeight

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .top, spacing: HomeCarouselMetrics.gap) {
                ForEach(Array(Self.skeletonIDs.enumerated()), id: \.element) { index, _ in
                    VStack(alignment: .leading, spacing: PPSpace.xs) {
                        RoundedRectangle(cornerRadius: PPCorner.small)
                            .fill(Color.ppSeparator.opacity(0.7))
                            .frame(height: 122)
                        Capsule().fill(Color.ppSeparator).frame(height: 12)
                        Capsule()
                            .fill(Color.ppSeparator)
                            .frame(width: 80, height: 10)
                        Spacer(minLength: 0)
                        Capsule()
                            .fill(Color.ppSoftRose)
                            .frame(
                                height: HomeVisualTokens.universalCartActionVisualHeight
                            )
                    }
                    .padding(PPSpace.xs)
                    .frame(
                        width: cardWidth,
                        height: cardHeight
                    )
                    .background(Color.ppSurfaceRaised)
                    .clipShape(
                        RoundedRectangle(
                            cornerRadius: HomeVisualTokens.universalCardCorner,
                            style: .continuous
                        )
                    )
                    .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, HomeCarouselMetrics.inset)
            .padding(.vertical, PPSpace.xs)
        }
        .contentMarginsCompat()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            HomeModelAdapter.localized(
                "home_pulse_section_loading",
                fallback: "Loading section"
            )
        )
    }
}

struct HomeRemoteImage: View {
    let urlString: String?
    let placeholder: UIImage?
    let contentMode: UIView.ContentMode
    var cacheKey: String? = nil
    var displaySize: CGSize? = nil
    var isPetPortrait = false
    var symbolTint: Color? = nil
    var placeholderBackground: Color = Color(uiColor: .ppSecondarySurface)
    var showsRetryAction = true

    var body: some View {
        AppRemoteImage(
            urlString: urlString,
            cacheKey: cacheKey,
            displaySize: displaySize,
            contentMode: swiftUIContentMode,
            fadeDuration: 0,
            showsRetryAction: showsRetryAction
        ) {
            placeholderView
        } failurePlaceholder: {
            placeholderView
        }
        .background(placeholderBackground)
        .clipped()
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var placeholderView: some View {
        if let placeholder {
            if placeholder.isSymbolImage {
                GeometryReader { proxy in
                    let side = min(proxy.size.width, proxy.size.height)
                    let iconSide = side > 0 ? min(30, side * 0.44) : 24
                    ZStack {
                        placeholderBackground
                        Image(uiImage: placeholder.withRenderingMode(.alwaysTemplate))
                            .resizable()
                            .scaledToFit()
                            .frame(width: iconSide, height: iconSide)
                            .foregroundStyle(symbolTint ?? Color.ppTextSecondary)
                    }
                    .frame(width: proxy.size.width, height: proxy.size.height)
                }
            } else {
                Image(uiImage: placeholder)
                    .resizable()
                    .aspectRatio(contentMode: swiftUIContentMode)
            }
        } else {
            placeholderBackground
        }
    }

    private var swiftUIContentMode: ContentMode {
        contentMode == .scaleAspectFit ? .fit : .fill
    }
}

// MARK: - HomeView Horizontal Scroll Motion System

/// Cascade entrance for Pet Switcher pills.
/// Each pill rises from the leading edge with staggered scale, opacity, and
/// horizontal translation — creating a gentle wave that draws the eye across
/// the rail without demanding attention.
private struct HomePetPillCascade: ViewModifier {
    let ordinal: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection
    @State private var revealed = false

    func body(content: Content) -> some View {
        content
            .opacity(reduceMotion || revealed ? 1 : 0)
            .scaleEffect(
                reduceMotion || revealed ? 1 : 0.92,
                anchor: semanticLeadingAnchor
            )
            .offset(
                x: reduceMotion || revealed
                    ? 0
                    : semanticSign * 14
            )
            .animation(
                reduceMotion
                    ? .easeOut(duration: 0.12)
                    : .spring(
                        response: 0.44,
                        dampingFraction: 0.78,
                        blendDuration: 0.06
                    )
                    .delay(Double(cappedOrdinal) * 0.04),
                value: revealed
            )
            .onAppear {
                guard !revealed else { return }
                // Fire on the next run-loop so the staged pose is rendered
                // before the spring transition begins.
                DispatchQueue.main.async {
                    revealed = true
                }
            }
    }

    private var cappedOrdinal: Int { min(ordinal, 5) }

    private var semanticSign: CGFloat {
        layoutDirection == .rightToLeft ? 1 : -1
    }

    private var semanticLeadingAnchor: UnitPoint {
        layoutDirection == .rightToLeft
            ? UnitPoint(x: 1, y: 0.5)
            : UnitPoint(x: 0, y: 0.5)
    }
}

// MARK: - Home horizontal cell appearance

/// Native scrolling supplies the spatial reveal. Keep cells fully rendered
/// at their final pose on first display, reuse, and horizontal/vertical flings.
extension View {
    func homeHorizontalCellReveal(
        ordinal _: Int,
        entranceAlreadyPlayed _: Bool
    ) -> some View {
        self
    }
}

extension View {
    @ViewBuilder
    func contentMarginsCompat() -> some View {
        if #available(iOS 17.0, *) {
            self.contentMargins(.horizontal, 0, for: .scrollContent)
        } else {
            self
        }
    }

    /// Lets soft cell elevation render outside the scroll viewport.
    ///
    /// A horizontal `ScrollView` clips to its own bounds, which cuts the
    /// elevation of cells that carry a shadow larger than the scroll content
    /// padding. Disabling the scroll clip keeps the cells' own geometry intact
    /// while allowing only their shadow to bleed.
    @ViewBuilder
    func scrollShadowClipDisabledCompat() -> some View {
        if #available(iOS 17.0, *) {
            self.scrollClipDisabled()
        } else {
            self
        }
    }
}

// MARK: - Home Pure Lens

/// Compatibility flag for older callers. Home renders PureLensCardV2 directly.
public enum PPHomePureLensFlags {
    public static var UseLensCardV2: Bool {
        get { PURE_LENS_USE_V2.boolValue }
        set { }
    }
}

@available(iOS 16.0, *)
struct HomePureLensSection: View {
    let motionReady: Bool
    let action: () -> Void

    var body: some View {
        PureLensCardV2(motionReady: motionReady, action: action)
            .tint(HomeLensPalette.accent)
    }
}

// MARK: - Home Pure Lens Environment Keys

private struct HomePureLensPressedKey: EnvironmentKey {
    static let defaultValue = false
}

private extension EnvironmentValues {
    var homePureLensIsPressed: Bool {
        get { self[HomePureLensPressedKey.self] }
        set { self[HomePureLensPressedKey.self] = newValue }
    }
}

/// Pure Lens optical palette — studio-crafted AI Vision identity.
/// Aligned pixel-perfect with the profile screen (PPPureLensVanguardCard) pattern:
/// - Brand Primary Crimson (#CB2654 / Color.ppPrimary) + Action Pressed
/// - Camera: Color.ppPrimary
/// - Recognition: Color.ppSuccess
/// - Discovery: Color.ppInfo
private enum HomePureLensColors {
    static let surface = Color.ppSurfaceElevated
    static let canvas = Color.ppSurfaceBase
    static let primaryText = Color.ppTextPrimary
    static let secondaryText = Color.ppTextSecondary

    /// Dynamic living signal tone: matches profile screen's Color.ppPrimary.
    static let signal = Color.ppPrimary

    /// Active pressed state for signal elements.
    static let signalPressed = Color.ppPressedAction

    static let onSignal = Color.white
    static let divider = Color.ppSurfaceBorder

    // Pipeline progression tones — exactly matching profile screen stepPills:
    static let camera = Color.ppPrimary
    static let recognition = Color.ppSuccess
    static let discovery = Color.ppInfo
    static let beaconDot = Color.ppPrimary
    static let emeraldSoft = Color.ppPrimary.opacity(0.12)
}

// MARK: - Living Optical Glass Surface

/// A studio-crafted, calm, quiet-luxury optical glass surface for Pure Lens.
///
/// Designed with Apple-grade refinement:
/// - Velvety Obsidian & Frosted Alabaster Substrate: Deep, quiet, natural depth.
/// - Subtle Ambient Light Field: A soft, tasteful whisper of emerald atmosphere.
/// - Apple Precision Hairline Border: Crisp, ultra-clean 0.75pt perimeter with subtle top light catch.
/// - Calm Tactile Interaction: Zero distracting spinning rings, zero neon shimmer, and smooth spring physics on press.
/// - Full Accessibility: Respects `reduceMotion`, `reduceTransparency`, and `colorSchemeContrast`.
struct HomePureLensLivingSurface: View {
    var cornerRadius: CGFloat = HomeVisualTokens.cardCorner
    var isPressed: Bool = false
    var showsBorder: Bool = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.layoutDirection) private var layoutDirection

    @State private var ambientBreathe = false

    private var isDark: Bool {
        colorScheme == .dark
    }

    private var isRTL: Bool {
        layoutDirection == .rightToLeft
    }

    var body: some View {
        ZStack {
            // Layer 1: Solid tactile foundation substrate
            cardShape
                .fill(foundationGradient)

            if !reduceTransparency {
                // Layer 2: Subtle Ambient Emerald Aura (Soft, calm, breathing gently)
                ambientAuraLayer

                // Layer 3: Inner Glass Vignette
                innerVignetteLayer
            }

            // Layer 4: Apple Precision Hairline Border
            if showsBorder {
                borderLayer
            }
        }
        .clipShape(cardShape)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 4.8).repeatForever(autoreverses: true)) {
                ambientBreathe = true
            }
        }
        .accessibilityHidden(true)
    }

    private var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    }

    // Foundation gradient: rich, calm, velvety obsidian in dark mode; pure frosted ceramic in light mode
    private var foundationGradient: LinearGradient {
        if isDark {
            return LinearGradient(
                colors: [
                    Color(red: 0.085, green: 0.095, blue: 0.125),
                    Color(red: 0.065, green: 0.075, blue: 0.100)
                ],
                startPoint: isRTL ? .topTrailing : .topLeading,
                endPoint: isRTL ? .bottomLeading : .bottomTrailing
            )
        } else {
            return LinearGradient(
                colors: [
                    Color.white,
                    Color(red: 0.968, green: 0.978, blue: 0.974)
                ],
                startPoint: isRTL ? .topTrailing : .topLeading,
                endPoint: isRTL ? .bottomLeading : .bottomTrailing
            )
        }
    }

    // MARK: - Subtle Ambient Aura Layer
    private var ambientAuraLayer: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let height = proxy.size.height

            // Soft localized emerald wash centered behind the camera icon side
            let auraX = isRTL ? width * 0.82 : width * 0.18
            let auraY = height * 0.50
            let scale: CGFloat = reduceMotion ? 1.0 : (ambientBreathe ? 1.04 : 0.96)

            RadialGradient(
                colors: [
                    HomePureLensColors.signal.opacity(isDark ? 0.12 : 0.06),
                    HomePureLensColors.signal.opacity(isDark ? 0.04 : 0.02),
                    Color.clear
                ],
                center: .center,
                startRadius: 8,
                endRadius: max(width, height) * 0.55
            )
            .frame(width: max(width, height) * 0.85, height: max(width, height) * 0.85)
            .position(x: auraX, y: auraY)
            .scaleEffect(scale)
            .blur(radius: 20)
        }
    }

    // MARK: - Inner Vignette & Rim Light
    private var innerVignetteLayer: some View {
        cardShape
            .stroke(
                LinearGradient(
                    colors: [
                        Color.white.opacity(isDark ? 0.12 : 0.60),
                        Color.clear,
                        (isDark ? Color.white : HomePureLensColors.signal).opacity(isDark ? 0.04 : 0.06)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: 1.0
            )
    }

    // MARK: - Apple Precision Hairline Border
    @ViewBuilder
    private var borderLayer: some View {
        ZStack {
            if contrast == .increased {
                cardShape
                    .strokeBorder(HomePureLensColors.primaryText, lineWidth: 1.5)
            } else {
                cardShape
                    .strokeBorder(
                        isDark ? Color.white.opacity(0.05) : Color(uiColor: .separator).opacity(0.20),
                        lineWidth: isDark ? 0.85 : 0.75
                    )

                // Delicate Top Edge Specular Hairline
                cardShape
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(isDark ? 0.14 : 0.35),
                                Color.white.opacity(isDark ? 0.06 : 0.15),
                                Color.clear
                            ],
                            startPoint: isRTL ? .trailing : .leading,
                            endPoint: isRTL ? .leading : .trailing
                        ),
                        lineWidth: 0.85
                    )
                    .mask(
                        VStack {
                            Rectangle()
                                .frame(height: 1.5)
                            Spacer()
                        }
                    )
            }
        }
    }
}

// MARK: - Preserved Pure Lens Card V1 (Neural Optical Chamber)

@available(iOS 16.0, *)
struct PureLensCardV1: View {
    let motionReady: Bool
    let motionAlreadyPlayed: Bool
    let onMotionSettled: () -> Void
    let action: () -> Void

    var body: some View {
        HomePureLensSectionV2(
            motionReady: motionReady,
            motionAlreadyPlayed: motionAlreadyPlayed,
            onMotionSettled: onMotionSettled,
            action: action
        )
    }
}

// MARK: - Pure Lens Home camera entry

@available(iOS 16.0, *)
struct PureLensCardV2: View {
    let motionReady: Bool
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.homeShelfViewportWidth) private var viewportWidth
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControlEnabled
    @Environment(\.homeVerticalScrollActive) private var scrollActive
    @Environment(\.isEnabled) private var isEnabled
    @ScaledMetric(relativeTo: .body) private var minimumPortraitWidth: CGFloat = 272

    // Match the companion hero's UIKit lifecycle in this hosted Home screen.
    @State private var applicationActive = false
    @State private var isInViewport = false
    @State private var lowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
    @State private var isOpening = false
    @State private var isButtonPressed = false
    @State private var focusPulse: CGFloat = 0
    @State private var hasAcquiredFocus = false
    @GestureState private var horizontalDrag: CGFloat? = nil
    @GestureState private var dragActive = false
    @State private var wasDragging = false

    private var cardWidth: CGFloat {
        max(1, viewportWidth - 2 * HomeVisualTokens.contentHorizontalMargin)
    }

    private var showsPortrait: Bool {
        !typeSize.isAccessibilitySize && cardWidth >= max(272, minimumPortraitWidth)
    }

    /// Low Power Mode permits one focus cycle and direct interactions.
    private var motionAllowed: Bool {
        isEnabled && applicationActive &&
        !reduceMotion && !voiceOverEnabled && !switchControlEnabled &&
        !typeSize.isAccessibilitySize
    }

    private var liveOpticsActive: Bool {
        motionReady && motionAllowed && isInViewport && !scrollActive &&
        showsPortrait && !isButtonPressed && !isOpening && horizontalDrag == nil &&
        (!lowPowerMode || !hasAcquiredFocus)
    }

    var body: some View {
        let title = Language.get("pure_lens_account_title", alter: nil) ?? ""
        let purpose = Language.get("home_pure_lens_subtitle", alter: nil) ?? ""
        let openCamera = Language.get("home_pure_lens_action", alter: nil) ?? ""
        let spokenAction = Language.get("home_pure_lens_a11y", alter: nil) ?? ""

        Button {
            // A vertical swipe can end inside this large button. Never treat
            // that release, or a viewfinder scrub, as a camera request.
            guard !wasDragging, !dragActive, horizontalDrag == nil, !isOpening else { return }
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            withAnimation(motionAllowed ? .spring(response: 0.28, dampingFraction: 0.82) : nil) {
                isOpening = true
            }
            action()
        } label: {
            HomeLensCardLabel(
                title: title,
                purpose: purpose,
                openCamera: openCamera,
                cardWidth: cardWidth,
                showsPortrait: showsPortrait,
                focusPulse: liveOpticsActive ? focusPulse : 0,
                motionAllowed: motionAllowed,
                contactX: motionAllowed ? horizontalDrag : nil,
                opening: isOpening && motionAllowed
            )
        }
        .buttonStyle(HomeLensPressStyle { pressed in
            if isButtonPressed != pressed {
                isButtonPressed = pressed
            }
        })
        .simultaneousGesture(
            // Use screen coordinates so a moving card cannot cancel out the
            // finger's travel. The scroll view still receives the same drag.
            DragGesture(minimumDistance: 10, coordinateSpace: .global)
                .updating($dragActive) { _, active, _ in
                    active = true
                }
                .updating($horizontalDrag) { value, translation, _ in
                    // Home includes touch tracking in scrollActive. Only the idle
                    // loop should pause for a finger moving across the viewfinder.
                    let drag = value.translation
                    guard motionAllowed, showsPortrait, !isOpening,
                          abs(drag.width) > max(12, abs(drag.height) * 1.25) else { return }
                    translation = drag.width
                }
                .onChanged { _ in
                    if !wasDragging { wasDragging = true }
                }
                .onEnded { _ in
                    clearDragAfterRelease()
                }
        )
        .onChange(of: wasDragging && !dragActive) { needsClear in
            // A parent pan can cancel before SwiftUI renders the active drag.
            // Observe the pending release so a later tap cannot stay blocked.
            if needsClear { clearDragAfterRelease() }
        }
        .task(id: isOpening) {
            // The presenter owns the real transition. Restore the card if presentation is declined.
            guard isOpening else { return }
            do { try await Task.sleep(nanoseconds: 480_000_000) } catch { return }
            guard !Task.isCancelled else { return }
            withAnimation(motionAllowed ? .easeOut(duration: 0.18) : nil) { isOpening = false }
        }
        .modifier(HomeMotionVisibility(isInViewport: $isInViewport))
        .onAppear {
            applicationActive = UIApplication.shared.applicationState == .active
            lowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            applicationActive = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            applicationActive = false
            settleWithoutAnimation()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
            applicationActive = false
            settleWithoutAnimation()
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
            lowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        .task(id: liveOpticsActive) {
            guard liveOpticsActive else {
                settleWithoutAnimation()
                return
            }
            await playFocus()
        }
        .onDisappear {
            applicationActive = false
            isOpening = false
            wasDragging = false
            isButtonPressed = false
            settleWithoutAnimation()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spokenAction))
        .accessibilityHint(Text(verbatim: purpose))
        .accessibilityAddTraits(.isButton)
        .accessibilityInputLabels([openCamera, title, spokenAction])
        .accessibilityIdentifier("home.pureLens.open")
    }

    private func clearDragAfterRelease() {
        // Keep the veto for this event only, including Button's release
        // callback. A subsequent tap or an accessibility action remains valid.
        DispatchQueue.main.async {
            guard !dragActive, wasDragging else { return }
            wasDragging = false
        }
    }

    @MainActor
    private func playFocus() async {
        // Split Focus E starts 140 ms into the preview. Each 3 s cycle uses
        // smoothstep to separate the strips, then a damped return and a hold.
        guard await waitForFocus(0.14) else { return }
        while !Task.isCancelled && liveOpticsActive {
            withAnimation(.timingCurve(1.0 / 3.0, 0, 2.0 / 3.0, 1, duration: 0.38)) {
                focusPulse = 1
            }
            guard await waitForFocus(0.38) else { return }
            withAnimation(.spring(response: 0.56, dampingFraction: 0.84)) {
                focusPulse = 0
            }
            guard await waitForFocus(0.62) else { return }
            hasAcquiredFocus = true
            guard !lowPowerMode, await waitForFocus(2.0) else { return }
        }
    }

    @MainActor
    private func waitForFocus(_ seconds: Double) async -> Bool {
        do {
            try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
        } catch {
            return false
        }
        return !Task.isCancelled && liveOpticsActive
    }

    private func settleWithoutAnimation() {
        guard focusPulse != 0 else { return }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            focusPulse = 0
        }
    }
}

/// Use exactly one visibility signal on each OS. Geometry is a fallback,
/// never a second writer competing with the native scroll threshold.
@available(iOS 15.0, *)
private struct HomeMotionVisibility: ViewModifier {
    @Binding var isInViewport: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.onScrollVisibilityChange(threshold: 0.25) { visible in
                isInViewport = visible
            }
        } else if #available(iOS 16.0, *) {
            let screen = UIScreen.main.bounds
            content.onGeometryChange(for: Bool.self) { proxy in
                let bounds = CGRect(origin: .zero, size: proxy.size)
                guard !bounds.isEmpty else { return false }
                if #available(iOS 17.0, *), let viewport = proxy.bounds(of: .scrollView), !viewport.isEmpty {
                    return bounds.intersection(viewport).height >= bounds.height * 0.25
                }
                let globalFrame = proxy.frame(in: .global)
                return globalFrame.intersection(screen).height >= bounds.height * 0.25
            } action: { visible in
                isInViewport = visible
            }
        } else {
            content
                .onAppear { isInViewport = true }
                .onDisappear { isInViewport = false }
        }
    }
}

private enum HomeLensPalette {
    static let accent = Color.ppPrimary
    static let focusMarker = Color(red: 1, green: 145.0 / 255, blue: 167.0 / 255)
    static let focusFrame = Color(red: 1, green: 250.0 / 255, blue: 242.0 / 255)
    static let splitLine = Color(red: 1, green: 249.0 / 255, blue: 239.0 / 255)
    static let darkSurface = Color.ppSurfaceElevated
    static let darkShutter = Color(red: 1, green: 0.686, blue: 0.757)
    static let darkInk = Color(red: 0.329, green: 0.078, blue: 0.149)
    static let darkLabel = Color(red: 1, green: 0.624, blue: 0.718)
}

@available(iOS 16.0, *)
private struct HomeLensCardLabel: View {
    let title: String
    let purpose: String
    let openCamera: String
    let cardWidth: CGFloat
    let showsPortrait: Bool
    let focusPulse: CGFloat
    let motionAllowed: Bool
    let contactX: CGFloat?
    let opening: Bool

    @Environment(\.layoutDirection) private var direction
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityShowButtonShapes) private var showButtonShapes
    @Environment(\.homePureLensIsPressed) private var isPressed

    private var scale: CGFloat { min(1.12, max(0.82, cardWidth / 388)) }
    private var pressed: Bool { motionAllowed && !opening && (isPressed || contactX != nil) }
    private var highContrast: Bool { contrast == .increased }
    private var surface: Color {
        if highContrast { return scheme == .dark ? .black : .white }
        return scheme == .dark ? HomeLensPalette.darkSurface : .white
    }
    private var shutter: Color {
        scheme == .dark ? HomeLensPalette.darkShutter : HomeLensPalette.accent
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: HomeVisualTokens.cardCorner, style: .continuous)
        let bandHeight = min(240, cardWidth * 101 / 388)

        VStack(spacing: 0) {
            if showsPortrait {
                // Expand the panorama over the footer without resizing the Home row.
                Color.clear.frame(height: bandHeight)
                    .overlay(alignment: .top) {
                        HomeLensSplitFocus(
                            width: cardWidth,
                            baseHeight: bandHeight,
                            focusPulse: focusPulse,
                            contactX: contactX,
                            pressed: pressed,
                            opening: opening,
                            highContrast: highContrast || reduceTransparency
                        )
                        .frame(width: cardWidth, height: bandHeight, alignment: .top)
                        .environment(\.layoutDirection, .leftToRight)
                        .animation(motionAllowed && contactX == nil
                                   ? .spring(response: 0.32, dampingFraction: 0.88) : nil,
                                   value: contactX != nil)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                    }
            }
            copyAndAction
                .opacity(opening && showsPortrait ? 0 : 1)
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .clipShape(shape)
        .background { shape.fill(surface) }
        .overlay {
            let edge = HomeVisualTokens.cardBorder(colorScheme: scheme, contrast: contrast)
            shape.strokeBorder(isPressed ? shutter : (highContrast ? Color.primary : edge),
                               lineWidth: isPressed ? 2 : HomeVisualTokens.cardBorderWidth(contrast: contrast))
                .allowsHitTesting(false)
        }
        .contentShape(shape)
        .scaleEffect(pressed ? 0.986 : 1)
    }

    private var copyAndAction: some View {
        let copy = VStack(alignment: .leading, spacing: 4 * scale) {
            Text(verbatim: title)
                .font(HomeFont.black((direction == .rightToLeft ? 27 : 30) * scale))
                .foregroundStyle(Color.ppTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Text(verbatim: purpose)
                .font(HomeFont.medium(max(15, 16.5 * scale)))
                .foregroundStyle(highContrast ? Color.primary : Color.ppTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }

        return Group {
            if showsPortrait {
                HStack(alignment: .top, spacing: 12 * scale) {
                    copy
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 8 * scale)
                    cameraAction
                        .frame(width: min(165, cardWidth * 0.30))
                        .padding(.top, -26 * scale)
                }
                .padding(.leading, 20 * scale)
                .padding(.trailing, 12 * scale)
                .padding(.bottom, 14 * scale)
                .frame(minHeight: 99 * scale, alignment: .top)
            } else {
                VStack(alignment: .leading, spacing: 16) {
                    copy
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) {
                            Image(systemName: "camera")
                            cameraTitle
                        }
                        .fixedSize()
                        cameraTitle
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, minHeight: HomeVisualTokens.minimumTouchTarget)
                    .foregroundStyle(shutterInk)
                    .background(shutter, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .padding(20)
            }
        }
    }

    private var cameraAction: some View {
        let diameter = 62 * scale
        return VStack(spacing: 6 * scale) {
            Image(systemName: "camera")
                .font(.system(size: 30 * scale, weight: .semibold))
                .foregroundStyle(shutterInk)
                .frame(width: diameter, height: diameter)
                .background(shutter, in: Circle())
                .background(Circle().fill(surface).padding(-6 * scale))
            cameraTitle
                .foregroundStyle(highContrast ? Color.primary : (scheme == .dark ? HomeLensPalette.darkLabel : Color.ppAccentText))
                .multilineTextAlignment(.center)
        }
        .scaleEffect(pressed ? 0.955 : 1)
        .brightness(pressed ? -0.105 : 0)
    }

    private var shutterInk: Color {
        scheme == .dark ? HomeLensPalette.darkInk : .white
    }

    private var cameraTitle: some View {
        Text(verbatim: openCamera)
            .font(HomeFont.bold(max(15, 16.5 * scale)))
            .underline(showButtonShapes)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Split Focus E uses a 388 × 101 panorama. The photo and both eye strips
/// zoom around the same image point, while the two masks stay stationary.
private struct HomeLensSplitFocus: View {
    let width: CGFloat
    let baseHeight: CGFloat
    let focusPulse: CGFloat
    let contactX: CGFloat?
    let pressed: Bool
    let opening: Bool
    let highContrast: Bool

    var body: some View {
        let unit = width / 388
        let axis = baseHeight * 52 / 101
        let travel = min(1, max(-1, (contactX ?? 0) / max(54, width * 0.25)))
        let displacement = contactX == nil ? 7 * focusPulse : 4.25 * travel
        let delta = displacement * unit
        let zoom: CGFloat = opening ? 1.05 : (pressed ? 1.031 : 1 + 0.035 * focusPulse)
        let bracketScale: CGFloat = opening ? 1.26 : (pressed ? 0.92 : 1 + 0.16 * focusPulse)
        let reveal: CGFloat = opening ? 50 : (pressed ? 6 : 0)
        let height = baseHeight + reveal * min(unit, 1.4)

        // At reference size the image starts at (-20, -69) and pivots at (194, 53).
        // Keep the eyes centered when the panorama reaches its height cap on iPad.
        let photo = Image(decorative: "homeLensFalcon")
            .resizable()
            .frame(width: 428 * unit, height: 428 * unit)
            .scaleEffect(zoom, anchor: UnitPoint(x: 0.5, y: 122.0 / 428.0))
            .offset(y: axis - 121 * unit + (pressed ? 0.65 * unit : 0))
            .frame(width: width, height: height, alignment: .top)

        ZStack(alignment: .topLeading) {
            photo
            photo.offset(x: delta)
                .mask(alignment: .top) {
                    Rectangle().frame(height: 21 * unit).offset(y: axis - 18 * unit)
                }
            photo.offset(x: -delta)
                .mask(alignment: .top) {
                    Rectangle().frame(height: 20 * unit).offset(y: axis + 3 * unit)
                }
            Rectangle()
                .fill(HomeLensPalette.splitLine)
                .frame(height: unit)
                .modifier(HomeLensSplitHighlight(displacement: displacement))
                .offset(y: axis + 2.5 * unit)

            ticks(unit: unit)
            focusFrame(unit: baseHeight / 101)
                .scaleEffect(bracketScale)
                .position(x: width / 2 + 7 * travel * unit, y: axis)
        }
        .frame(width: width, height: height, alignment: .top)
        .clipped()
    }

    private func ticks(unit: CGFloat) -> some View {
        Canvas { context, _ in
            for index in 0...28 {
                let major = index.isMultiple(of: 7)
                let x = CGFloat(26 + index * 12) * unit
                var tick = Path()
                tick.move(to: CGPoint(x: x, y: 0))
                tick.addLine(to: CGPoint(x: x, y: (major ? 8 : 4) * unit))
                context.stroke(tick, with: .color(Color.white.opacity(major ? 0.83 : 0.48)),
                               lineWidth: highContrast ? 1.4 : 0.85 * unit)
            }
        }
    }

    private func focusFrame(unit: CGFloat) -> some View {
        HomeLensFocusBrackets()
            .stroke(highContrast ? Color.white : HomeLensPalette.focusFrame,
                    style: StrokeStyle(lineWidth: (highContrast ? 2.5 : 1.75) * unit,
                                       lineCap: .round, lineJoin: .round))
            .frame(width: 182 * unit, height: 66 * unit)
            .overlay {
                VStack(spacing: 0) {
                    marker(unit: unit)
                    Spacer(minLength: 0)
                    marker(unit: unit).rotationEffect(.degrees(180))
                }
                .frame(height: 80 * unit)
            }
            .shadow(color: .black.opacity(0.32), radius: 1, y: 0.5)
    }

    private func marker(unit: CGFloat) -> some View {
        Path { path in
            path.move(to: .zero)
            path.addLine(to: CGPoint(x: 8 * unit, y: 0))
            path.addLine(to: CGPoint(x: 4 * unit, y: 6 * unit))
            path.closeSubpath()
        }
        .fill(HomeLensPalette.focusMarker)
        .frame(width: 8 * unit, height: 6 * unit)
    }
}

/// The seam reaches full brightness at four points of travel, before the
/// strips reach seven. Interpolate only the hairline for that nonlinear fade.
private struct HomeLensSplitHighlight: AnimatableModifier {
    var displacement: CGFloat

    var animatableData: CGFloat {
        get { displacement }
        set { displacement = newValue }
    }

    func body(content: Content) -> some View {
        content.opacity(0.55 * Double(min(1, abs(displacement) / 4)))
    }
}

private struct HomeLensFocusBrackets: Shape {
    func path(in rect: CGRect) -> Path {
        let length = rect.width * 15 / 182
        let radius = rect.width * 5 / 182
        var path = Path()
        for x in [rect.minX, rect.maxX] {
            for y in [rect.minY, rect.maxY] {
                let dx: CGFloat = x == rect.minX ? 1 : -1
                let dy: CGFloat = y == rect.minY ? 1 : -1
                path.move(to: CGPoint(x: x + dx * length, y: y))
                path.addLine(to: CGPoint(x: x + dx * radius, y: y))
                path.addQuadCurve(to: CGPoint(x: x, y: y + dy * radius),
                                  control: CGPoint(x: x, y: y))
                path.addLine(to: CGPoint(x: x, y: y + dy * length))
            }
        }
        return path
    }
}

private struct HomeLensPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var onPressChanged: ((Bool) -> Void)? = nil

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .environment(\.homePureLensIsPressed, configuration.isPressed)
            .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.88),
                       value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { pressed in
                onPressChanged?(pressed)
            }
    }
}

// MARK: - Home Pure Lens Section V2 (Living Neural Optical Chamber)

private enum HomePureLensV2Metrics {
    static let maximumCardWidth: CGFloat = 820
    static let apertureSize: CGFloat = 106
    static let accessibilityApertureSize: CGFloat = 118
    static let cornerRadius: CGFloat = 18
    static let laserBeamHeight: CGFloat = 2.0
}

@available(iOS 16.0, *)
struct HomePureLensSectionV2: View {
    let motionReady: Bool
    let motionAlreadyPlayed: Bool
    let onMotionSettled: () -> Void
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.scenePhase) private var scenePhase

    @FocusState private var isFocused: Bool
    @State private var readinessResolved = false
    @State private var didReportMotionSettled = false
    // `HomePureLensV2ButtonStyle` injects this value directly into this
    // button's configuration label, so the chamber and launch affordance stay
    // synchronized with the actual press lifecycle.
    @Environment(\.homePureLensIsPressed) private var isPressed
    @State private var laserOffset: CGFloat = -42.0
    @State private var laserOpacity: Double = 0.8
    @State private var ambientBreath: CGFloat = 1.0
    @State private var reticleAngle: Double = 0.0

    var body: some View {
        Button(action: performAction) {
            HStack(alignment: .center, spacing: PPSpace.base) {
                Image(systemName: "viewfinder")
                    .font(.system(size: 26, weight: .regular))
                    .foregroundStyle(Color.homeTextPrimary)
                    .frame(width: 52, height: 52)
                    .background(Color.ppSecondarySurface, in: RoundedRectangle(
                        cornerRadius: HomeVisualTokens.compactCardCorner,
                        style: .continuous
                    ))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: PPSpace.xs) {
                    Text(HomeModelAdapter.localized("pure_lens_account_title", fallback: "Pure Lens"))
                        .font(HomeFont.medium(20))
                        .foregroundStyle(Color.homeTextPrimary)
                    Text(HomeModelAdapter.localized(
                        "home_pure_lens_subtitle",
                        fallback: "Identify animal breeds, analyze dietary nutrition, and discover tailored products."
                    ))
                        .font(HomeFont.footnote())
                        .foregroundStyle(Color.homeTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.forward")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.homeTextSecondary)
                    .accessibilityHidden(true)
            }
            .padding(PPSpace.base)
            .background(Color.homeSurface, in: RoundedRectangle(
                cornerRadius: HomeVisualTokens.cardCorner,
                style: .continuous
            ))
            .contentShape(Rectangle())
        }
        .buttonStyle(PPHomeSurfacePressStyle(reduceMotion: reduceMotion))
        .focused($isFocused)
        .onAppear { settleReadinessWithoutAnimation() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(HomeModelAdapter.localized(
            "pure_lens_account_a11y",
            fallback: "Pure Lens. Camera, recognition, and marketplace discovery."
        ))
        .accessibilityHint(HomeModelAdapter.localized(
            "pure_lens_account_hint",
            fallback: "Opens the animal discovery camera"
        ))
        .accessibilityIdentifier("home.pureLens.open")
    }

    // MARK: - Subviews

    private var telemetryHeader: some View {
        HStack(alignment: .center) {
            // Live AI Beacon
            HStack(spacing: 5) {
                ZStack {
                    Circle()
                        .fill(palette.signal.opacity(0.35))
                        .frame(width: 12, height: 12)
                        .scaleEffect(reduceMotion ? 1.0 : ambientBreath)
                    Circle()
                        .fill(palette.signal)
                        .frame(width: 6, height: 6)
                        .shadow(color: palette.signal.opacity(0.7), radius: 2)
                }

                Text(HomeModelAdapter.localized(
                    "pure_lens_account_live_vision",
                    fallback: "LIVE AI VISION"
                ))
                    .font(HomeFont.bold(11))
                    .foregroundStyle(palette.signal)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(palette.signal.opacity(colorScheme == .dark ? 0.14 : 0.08), in: Capsule())
            .overlay(Capsule().strokeBorder(palette.signal.opacity(0.22), lineWidth: 0.75))

            Spacer()
        }
    }

    private var compactApertureLayout: some View {
        HStack(alignment: .center, spacing: 12) {
            // Copy + Multimodal Capabilities Column
            VStack(alignment: .leading, spacing: 3) {
                // Header group: Eyebrow + Title with reduced vertical space
                VStack(alignment: .leading, spacing: 1) {
                    Text(HomeModelAdapter.localized(
                        "pure_lens_account_section",
                        fallback: Language.isRTL() ? "الاكتشاف البصري" : "Visual Discovery"
                    ))
                    .font(HomeFont.bold(11))
                    .foregroundStyle(palette.signal)

                    Text(HomeModelAdapter.localized(
                        "pure_lens_account_title",
                        fallback: Language.isRTL() ? "بيور لينس" : "Pure Lens"
                    ))
                    .font(HomeFont.bold(20))
                    .foregroundStyle(palette.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                }

                Text(HomeModelAdapter.localized(
                    "home_pure_lens_subtitle",
                    fallback: Language.isRTL()
                        ? "تعرّف على الحيوان وسلالته، حلل جودة غذائه، واكتشف احتياجاته فوراً."
                        : "Identify animal breeds, analyze dietary nutrition, and discover tailored products."
                ))
                .font(HomeFont.footnote())
                .foregroundStyle(palette.secondaryText)
                .lineSpacing(1.5)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

                // Inline capability strip seamlessly integrated under copy
                capabilityStrip
                    .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)

            // Neural Optical Aperture Chamber
            HomePureLensV2Chamber(
                readinessResolved: presentationReady,
                laserOffset: laserOffset,
                laserOpacity: laserOpacity,
                reticleAngle: reticleAngle,
                size: HomePureLensV2Metrics.apertureSize
            )
        }
    }

    private var stackedApertureLayout: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(HomeModelAdapter.localized(
                        "pure_lens_account_section",
                        fallback: Language.isRTL() ? "الاكتشاف البصري" : "Visual Discovery"
                    ))
                    .font(HomeFont.bold(11))
                    .foregroundStyle(palette.signal)

                    Text(HomeModelAdapter.localized(
                        "pure_lens_account_title",
                        fallback: Language.isRTL() ? "عدسة بيور الذكية" : "Pure Lens"
                    ))
                    .font(HomeFont.bold(20))
                    .foregroundStyle(palette.primaryText)
                }

                Text(HomeModelAdapter.localized(
                    "home_pure_lens_subtitle",
                    fallback: Language.isRTL()
                        ? "تعرّف على الحيوان وسلالته، حلل جودة غذائه، واكتشف احتياجاته فوراً."
                        : "Identify animal breeds, analyze dietary nutrition, and discover tailored products."
                ))
                .font(HomeFont.footnote())
                .foregroundStyle(palette.secondaryText)

                capabilityStrip
                    .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HomePureLensV2Chamber(
                readinessResolved: presentationReady,
                laserOffset: laserOffset,
                laserOpacity: laserOpacity,
                reticleAngle: reticleAngle,
                size: HomePureLensV2Metrics.accessibilityApertureSize
            )
            .frame(maxWidth: .infinity)
        }
    }

    private var capabilityStrip: some View {
        HStack(spacing: 5) {
            capabilityPill(
                icon: "pawprint.fill",
                title: HomeModelAdapter.localized(
                    "pure_lens_account_capability_breeds",
                    fallback: "Breeds"
                ),
                color: palette.signal
            )
            capabilityPill(
                icon: "leaf.fill",
                title: HomeModelAdapter.localized(
                    "pure_lens_account_capability_diet",
                    fallback: "Diet"
                ),
                color: Color.green
            )
            capabilityPill(
                icon: "cross.case.fill",
                title: HomeModelAdapter.localized(
                    "pure_lens_account_capability_health",
                    fallback: "Health"
                ),
                color: Color.teal
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func capabilityPill(icon: String, title: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(color)
            Text(title)
                .font(HomeFont.medium(11))
                .foregroundStyle(palette.primaryText)
                .lineLimit(1)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(color.opacity(colorScheme == .dark ? 0.12 : 0.07), in: Capsule())
        .overlay(Capsule().strokeBorder(color.opacity(0.18), lineWidth: 0.75))
    }

    private var shutterLauncherDeck: some View {
        HStack(spacing: 8) {
            // Optical Shutter Iris
            ZStack {
                Circle()
                    .fill(palette.signal.opacity(isPressed ? 0.25 : 0.12))
                    .frame(width: 28, height: 28)

                Image(systemName: "camera.viewfinder")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(isPressed ? palette.signalPressed : palette.signal)
                    .rotationEffect(.degrees(isPressed && !reduceMotion ? 45 : 0))
            }

            Text(HomeModelAdapter.localized(
                "home_pure_lens_action",
                fallback: Language.isRTL() ? "افتح العدسة للتعرف الذكي" : "Activate AI Visual Scanner"
            ))
            .font(HomeFont.bold(13))
            .foregroundStyle(palette.primaryText)
            .lineLimit(1)

            Spacer()

            // Directional Scan Pill
            HStack(spacing: 3) {
                Text(HomeModelAdapter.localized(
                    "pure_lens_account_live_scan",
                    fallback: "Live Scan"
                ))
                    .font(HomeFont.bold(11))
                    .foregroundStyle(palette.signal)

                Image(systemName: Language.isRTL() ? "chevron.left" : "chevron.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(palette.signal)
                    .offset(x: isPressed && !reduceMotion ? (Language.isRTL() ? -3 : 3) : 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(palette.signal.opacity(0.10), in: Capsule())
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous)
                .fill(palette.shutterSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous)
                .strokeBorder(palette.divider, lineWidth: 0.75)
        )
    }

    private var cardSurface: some View {
        HomePureLensLivingSurface(
            cornerRadius: HomePureLensV2Metrics.cornerRadius,
            isPressed: isPressed,
            showsBorder: false
        )
    }

    private var cardBorder: some View {
        cardShape
            .strokeBorder(
                isFocused
                    ? palette.signal
                    : (contrast == .increased ? palette.primaryText : palette.divider.opacity(0.30)),
                lineWidth: isFocused
                    ? (contrast == .increased ? 3 : 2.4)
                    : HomeVisualTokens.cardBorderWidth(contrast: contrast)
            )
            .accessibilityHidden(true)
    }

    private var cardShape: RoundedRectangle {
        RoundedRectangle(
            cornerRadius: HomePureLensV2Metrics.cornerRadius,
            style: .continuous
        )
    }

    private var palette: HomePureLensV2Palette {
        HomePureLensV2Palette(
            colorScheme: colorScheme,
            reduceTransparency: reduceTransparency
        )
    }

    private var usesAccessibilityLayout: Bool {
        switch dynamicTypeSize {
        case .xxLarge,
             .xxxLarge,
             .accessibility1,
             .accessibility2,
             .accessibility3,
             .accessibility4,
             .accessibility5:
            return true
        default:
            return false
        }
    }

    private var presentationReady: Bool {
        reduceMotion || motionAlreadyPlayed || readinessResolved
    }

    // MARK: - Actions & Motion Choreography

    @MainActor
    private func performAction() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        settleReadinessWithoutAnimation()
        action()
    }

    @MainActor
    private func settleReadinessWithoutAnimation() {
        if !readinessResolved {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                readinessResolved = true
            }
        }
        reportMotionSettledIfNeeded()
    }

    @MainActor
    private func reportMotionSettledIfNeeded() {
        guard !motionAlreadyPlayed, !didReportMotionSettled else { return }
        didReportMotionSettled = true
        onMotionSettled()
    }

    @MainActor
    private func runReadinessResolve() async {
        guard motionReady else { return }

        if reduceMotion || motionAlreadyPlayed || scenePhase != .active {
            settleReadinessWithoutAnimation()
            return
        }

        guard !readinessResolved else {
            reportMotionSettledIfNeeded()
            return
        }

        withAnimation(.easeOut(duration: 0.22)) {
            readinessResolved = true
        }

        do {
            try await Task.sleep(nanoseconds: 220_000_000)
        } catch {
            return
        }

        guard !Task.isCancelled, scenePhase == .active else { return }
        reportMotionSettledIfNeeded()
    }

    private func startAmbientMotion() {
        guard !reduceMotion else { return }

        // Subtle breathing animation
        withAnimation(
            .easeInOut(duration: 2.8)
                .repeatForever(autoreverses: true)
        ) {
            ambientBreath = 1.08
        }

        // Slow laser scanning sweep
        withAnimation(
            .easeInOut(duration: 2.8)
                .repeatForever(autoreverses: true)
        ) {
            laserOffset = 42.0
            laserOpacity = 0.95
        }

        // Ambient reticle rotation
        withAnimation(
            .linear(duration: 24.0)
                .repeatForever(autoreverses: false)
        ) {
            reticleAngle = 360.0
        }
    }
}

// MARK: - Living Neural Optical Chamber

private struct HomePureLensV2Chamber: View {
    let readinessResolved: Bool
    let laserOffset: CGFloat
    let laserOpacity: Double
    let reticleAngle: Double
    let size: CGFloat

    @Environment(\.homePureLensIsPressed) private var isPressed
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        ZStack {
            // Chamber Well Foundation
            chamberShape
                .fill(palette.chamberBackground)

            // Dynamic Prismatic Core Glow
            if !reduceTransparency {
                chamberShape
                    .fill(
                        RadialGradient(
                            colors: [
                                palette.signal.opacity(colorScheme == .dark ? 0.38 : 0.22),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: 2,
                            endRadius: size * 0.48
                        )
                    )
            }

            // Concentric Coordinate Reticle Rings
            Circle()
                .stroke(
                    palette.chamberContent.opacity(contrast == .increased ? 0.35 : 0.12),
                    style: StrokeStyle(lineWidth: 1, dash: [3, 4])
                )
                .frame(width: size * 0.78, height: size * 0.78)
                .rotationEffect(.degrees(reduceMotion ? 0 : reticleAngle))

            Circle()
                .stroke(
                    palette.signal.opacity(0.24),
                    lineWidth: 0.75
                )
                .frame(width: size * 0.52, height: size * 0.52)

            // Holographic Animal Specimen Glyph
            Image(systemName: "pawprint.fill")
                .font(.system(size: size * 0.28, weight: .bold))
                .foregroundStyle(palette.chamberContent)
                .scaleEffect(isPressed ? 0.92 : (readinessResolved ? 1.0 : 0.96))
                .blur(radius: isPressed || !readinessResolved ? 0.8 : 0)
                .shadow(color: palette.signal.opacity(0.4), radius: 6)

            // Laser Scanning Beam
            if !reduceMotion {
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.clear,
                                palette.signal.opacity(laserOpacity),
                                Color.clear
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: size * 0.85, height: HomePureLensV2Metrics.laserBeamHeight)
                    .offset(y: laserOffset)
                    .shadow(color: palette.signal, radius: 4)
                    .allowsHitTesting(false)
            }

            // Precision Caliper Brackets
            HomePureLensFocusCorners()
                .stroke(
                    palette.chamberContent.opacity(contrast == .increased ? 1.0 : 0.85),
                    style: StrokeStyle(
                        lineWidth: contrast == .increased ? 2.6 : 1.8,
                        lineCap: .round,
                        lineJoin: .round
                    )
                )
                .padding(size * 0.14)
                .scaleEffect(caliperScale)
                .animation(.spring(response: 0.28, dampingFraction: 0.72), value: isPressed)

            // Laser Lock Status Indicator (top-trailing)
            Circle()
                .fill(readinessResolved ? Color.green : palette.signal)
                .frame(width: 8, height: 8)
                .overlay(
                    Circle().strokeBorder(Color.white.opacity(0.8), lineWidth: 1)
                )
                .shadow(color: (readinessResolved ? Color.green : palette.signal).opacity(0.8), radius: 4)
                .padding(size * 0.10)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        }
        .frame(width: size, height: size)
        .clipShape(chamberShape)
        .overlay(
            chamberShape
                .strokeBorder(
                    palette.chamberContent.opacity(contrast == .increased ? 0.55 : 0.20),
                    lineWidth: contrast == .increased ? 1.5 : 0.75
                )
        )
    }

    private var caliperScale: CGFloat {
        if reduceMotion { return 1.0 }
        if isPressed { return 0.92 }
        return readinessResolved ? 1.0 : 1.06
    }

    private var chamberShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous)
    }

    private var palette: HomePureLensV2Palette {
        HomePureLensV2Palette(
            colorScheme: colorScheme,
            reduceTransparency: reduceTransparency
        )
    }
}

// MARK: - Palette & ButtonStyle

private struct HomePureLensV2Palette {
    let colorScheme: ColorScheme
    let reduceTransparency: Bool

    private var isDark: Bool {
        colorScheme == .dark
    }

    var surfaceBase: Color {
        HomePureLensColors.surface
    }

    var primaryText: Color {
        HomePureLensColors.primaryText
    }

    var secondaryText: Color {
        HomePureLensColors.secondaryText
    }

    var signal: Color {
        HomePureLensColors.signal
    }

    var signalPressed: Color {
        HomePureLensColors.signalPressed
    }

    var chamberBackground: Color {
        isDark ? HomePureLensColors.surface : HomePureLensColors.primaryText
    }

    var chamberContent: Color {
        isDark ? HomePureLensColors.primaryText : HomePureLensColors.surface
    }

    var shutterSurface: Color {
        if reduceTransparency {
            return HomePureLensColors.surface
        }
        return isDark ? Color.white.opacity(0.06) : HomePureLensColors.surface.opacity(0.85)
    }

    var chipSurface: Color {
        isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.04)
    }

    var divider: Color {
        HomePureLensColors.divider
    }
}

private struct HomePureLensV2ButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .environment(\.homePureLensIsPressed, configuration.isPressed)
            .scaleEffect(
                configuration.isPressed && !reduceMotion ? 0.985 : 1
            )
            .opacity(configuration.isPressed ? 0.96 : 1)
            .animation(
                reduceMotion
                    ? nil
                    : .spring(response: 0.24, dampingFraction: 0.72),
                value: configuration.isPressed
            )
    }
}

// MARK: - Home Pure Lens Section V1 (Preserved Layout)

@available(iOS 16.0, *)
struct HomePureLensSectionV1: View {
    let motionReady: Bool
    let motionAlreadyPlayed: Bool
    let onMotionSettled: () -> Void
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase
    @FocusState private var isFocused: Bool
    @State private var readinessResolved = false
    @State private var didReportMotionSettled = false
    @ScaledMetric(relativeTo: .body) private var actionMinimumHeight: CGFloat =
        HomePureLensMetrics.actionMinimumHeight

    var body: some View {
        Button(action: performAction) {
            VStack(spacing: 0) {
                thresholdLayout
                focusDeck
            }
            .frame(maxWidth: .infinity)
            .background(HomePureLensCardSurface())
            .clipShape(cardShape)
            .overlay(cardBorder)
            .contentShape(cardShape)
            .shadow(
                color: contrast == .increased || colorScheme == .dark
                    ? .clear
                    : PPShadow.card.color,
                radius: PPShadow.card.radius,
                x: PPShadow.card.x,
                y: PPShadow.card.y
            )
        }
        .buttonStyle(HomePureLensButtonStyle())
        .frame(maxWidth: HomePureLensMetrics.maximumCardWidth)
        .focused($isFocused)
        .hoverEffect(.highlight)
        .task(id: HomePureLensMotionTaskID(
            motionReady: motionReady,
            reduceMotion: reduceMotion,
            motionAlreadyPlayed: motionAlreadyPlayed,
            sceneIsActive: scenePhase == .active
        )) {
            await runReadinessResolve()
        }
        .onDisappear {
            settleReadinessWithoutAnimation()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(HomeModelAdapter.localized(
            "pure_lens_account_a11y",
            fallback: "Pure Lens. Camera, recognition, and marketplace discovery."
        ))
        .accessibilityHint(HomeModelAdapter.localized(
            "pure_lens_account_hint",
            fallback: "Opens the animal discovery camera"
        ))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("home.pureLens.open")
    }

    @ViewBuilder
    private var thresholdLayout: some View {
        if usesAccessibilityLayout {
            stackedThresholdLayout
        } else {
            compactThresholdLayout
        }
    }

    /// The Home entry point is a launch affordance, not a camera session, so
    /// its identity lives in one instrument rather than in decoration: a
    /// rectangular optical well at the trailing edge, and a focus deck whose
    /// rail bridges that well back to the copy. Every other Home gateway uses
    /// circular artwork above a filled footer button; this card deliberately
    /// does neither, which is what keeps it from being interchangeable with
    /// Adoption or Care while still using the same surface, corner, type and
    /// spacing tokens.
    private var compactThresholdLayout: some View {
        HStack(alignment: .center, spacing: 0) {
            copyPanel
                .padding(PPSpace.base)
                .frame(
                    maxWidth: .infinity,
                    minHeight: HomePureLensMetrics.minimumHeaderHeight,
                    alignment: .leading
                )
                .layoutPriority(1)

            HomePureLensReticle(readinessResolved: presentationReady)
                .padding(.vertical, PPSpace.sm)
                .padding(.trailing, PPSpace.base)
        }
    }

    private var stackedThresholdLayout: some View {
        VStack(alignment: .leading, spacing: 0) {
            copyPanel
                .padding(
                    usesAccessibilityLayout ? PPSpace.lg : PPSpace.base
                )
                .frame(maxWidth: .infinity, alignment: .leading)

            HomePureLensReticle(
                readinessResolved: presentationReady,
                size: HomePureLensMetrics.accessibilityLensMarkSize
            )
            .frame(maxWidth: .infinity)
            .padding(.horizontal, PPSpace.base)
            .padding(.bottom, PPSpace.sm)
        }
    }

    private var copyPanel: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            HStack(alignment: .firstTextBaseline, spacing: PPSpace.xs) {
                // The reticle beside this copy is already the viewfinder, so the
                // eyebrow names the outcome instead of repeating the
                // instrument: Pure Lens is a search field made of a camera.
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(palette.signal)
                    .accessibilityHidden(true)

                Text(eyebrow)
                    .font(HomeFont.bold(12))
                    .foregroundStyle(palette.eyebrowText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text(title)
                .font(HomeFont.bold(25))
                .foregroundStyle(palette.primaryText)
                .fixedSize(horizontal: false, vertical: true)

            Text(outcome)
                .font(HomeFont.callout())
                .foregroundStyle(palette.secondaryText)
                .lineSpacing(2)
                .lineLimit(usesAccessibilityLayout ? nil : 2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The former footer bar drew a filled circle, a title and a chevron inside
    /// its own surface, so the card presented two press affordances for one
    /// action. The deck keeps the action title and its direction cue but stops
    /// impersonating a button: the rail is the instrument's baseline and the
    /// only enclosing `Button` remains the single press target.
    private var focusDeck: some View {
        HomePureLensFocusDeck(
            title: actionTitle,
            minimumHeight: actionMinimumHeight,
            readinessResolved: presentationReady
        )
        .offset(y: reduceMotion || presentationReady ? 0 : 3)
    }

    private var cardBorder: some View {
        cardShape
            .strokeBorder(
                isFocused
                    ? palette.signal
                    : (contrast == .increased ? palette.primaryText : palette.divider.opacity(0.30)),
                lineWidth: isFocused
                    ? (contrast == .increased ? 3 : 2.4)
                    : HomeVisualTokens.cardBorderWidth(contrast: contrast)
            )
            .accessibilityHidden(true)
    }

    private var cardShape: RoundedRectangle {
        RoundedRectangle(
            cornerRadius: HomeVisualTokens.cardCorner,
            style: .continuous
        )
    }

    private var palette: HomePureLensPalette {
        HomePureLensPalette(
            colorScheme: colorScheme,
            reduceTransparency: reduceTransparency
        )
    }

    private var eyebrow: String {
        HomeModelAdapter.localized(
            "pure_lens_account_section",
            fallback: "Visual Discovery"
        )
    }

    private var title: String {
        HomeModelAdapter.localized(
            "pure_lens_account_title",
            fallback: "Pure Lens"
        )
    }

    private var outcome: String {
        HomeModelAdapter.localized(
            "home_pure_lens_subtitle",
            fallback: "Recognize an animal and discover what fits it."
        )
    }

    private var actionTitle: String {
        HomeModelAdapter.localized(
            "home_pure_lens_action",
            fallback: "Open camera"
        )
    }

    private var usesAccessibilityLayout: Bool {
        switch dynamicTypeSize {
        case .xxLarge,
             .xxxLarge,
             .accessibility1,
             .accessibility2,
             .accessibility3,
             .accessibility4,
             .accessibility5:
            return true
        default:
            return false
        }
    }

    private var presentationReady: Bool {
        reduceMotion || motionAlreadyPlayed || readinessResolved
    }

    @MainActor
    private func performAction() {
        settleReadinessWithoutAnimation()
        action()
    }

    @MainActor
    private func settleReadinessWithoutAnimation() {
        if !readinessResolved {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                readinessResolved = true
            }
        }

        reportMotionSettledIfNeeded()
    }

    @MainActor
    private func reportMotionSettledIfNeeded() {
        guard !motionAlreadyPlayed, !didReportMotionSettled else { return }
        didReportMotionSettled = true
        onMotionSettled()
    }

    @MainActor
    private func runReadinessResolve() async {
        guard motionReady else { return }

        if reduceMotion || motionAlreadyPlayed || scenePhase != .active {
            settleReadinessWithoutAnimation()
            return
        }

        guard !readinessResolved else {
            reportMotionSettledIfNeeded()
            return
        }

        withAnimation(
            .easeOut(duration: HomePureLensMetrics.readinessDuration)
        ) {
            readinessResolved = true
        }

        do {
            try await Task.sleep(
                nanoseconds: HomePureLensMetrics.readinessDurationNanoseconds
            )
        } catch {
            return
        }

        guard !Task.isCancelled, scenePhase == .active else { return }
        reportMotionSettledIfNeeded()
    }
}

private struct HomePureLensMotionTaskID: Hashable {
    let motionReady: Bool
    let reduceMotion: Bool
    let motionAlreadyPlayed: Bool
    let sceneIsActive: Bool
}

private enum HomePureLensMetrics {
    /// Compact Home geometry: the previous stacked camera viewport made the
    /// entry card consume a full feed beat before its action rail. The new
    /// optical mark keeps the same visual story in a 92pt header.
    static let minimumHeaderHeight: CGFloat = 92
    static let lensMarkSize: CGFloat = 76
    static let accessibilityLensMarkSize: CGFloat = 96
    // The chamber remains the visual anchor but now sits roughly 10% shorter
    // than the former scanner viewport, so it reads as a native Home module.
    static let chamberHeight: CGFloat = 112
    static let maximumChamberHeight: CGFloat = 128
    static let accessibilityMaximumChamberHeight: CGFloat = 142
    static let compactChamberWidth: CGFloat = 132
    static let regularChamberWidth: CGFloat = 280
    static let compactMinimumCopyWidth: CGFloat = 174
    static let regularMinimumCopyWidth: CGFloat = 300
    static let minimumTwoZoneHeight: CGFloat = 150
    static let actionMinimumHeight: CGFloat = 46
    static let maximumCardWidth: CGFloat = 820

    // MARK: Reticle

    /// The reticle is a rounded viewfinder well, not a circular badge. Every
    /// interior element is derived from its edge length so the compact and
    /// accessibility sizes stay proportionally identical.
    static let reticleWellCorner: CGFloat = PPCorner.medium
    static let reticleBracketInsetRatio: CGFloat = 0.16
    static let reticleSubjectRatio: CGFloat = 0.29
    static let reticleBloomRatio: CGFloat = 0.46
    static let reticleLockRatio: CGFloat = 0.105
    static let reticleLockInsetRatio: CGFloat = 0.11

    // MARK: Focus deck

    /// The rail spans the card's whole inner width so the instrument reads as
    /// one continuous element instead of a footer strip. The index rests under
    /// the reticle and travels toward the copy while the press racks focus.
    static let focusRailBandHeight: CGFloat = 6
    static let focusRailHeight: CGFloat = 2
    static let focusRailContrastHeight: CGFloat = 3
    static let focusIndexWidth: CGFloat = 30
    static let focusIndexHeight: CGFloat = 4
    static let focusIndexContrastHeight: CGFloat = 5
    static let focusStopDiameter: CGFloat = 3
    /// Fixed scale marks, normalized from the leading edge. They are the
    /// instrument's engraving, never data: this card receives no model.
    static let focusStops: [CGFloat] = [0.20, 0.50, 0.80]

    // MARK: Rack-focus feedback

    /// One press-driven rack. Both legs stay inside the feedback budget and
    /// resolve to the locked pose, so an interrupted tap never leaves the
    /// reticle soft.
    static let rackOpenDuration: Double = 0.12
    static let rackLockDuration: Double = 0.20
    static let indexTravelDuration: Double = 0.22
    static let indexReturnDuration: Double = 0.18

    static let chamberBorderOpacity: Double = 0.08
    static let outerRingOpacity: Double = 0.08
    static let apertureRingOpacity: Double = 0.38
    static let scanLineOpacity: Double = 0.50
    static let scanLineHeight: CGFloat = 1.5
    static let readinessDuration: Double = 0.18
    static let readinessDurationNanoseconds: UInt64 = 180_000_000

    // MARK: Autofocus cycle

    /// A single autofocus pass begins soon after the card is genuinely
    /// visible. It communicates the Pure Lens capability without becoming a
    /// spinner, a progress indicator, or a permanent decorative loop.
    static let focusRestHold: UInt64 = 340_000_000
    static let focusHuntHold: UInt64 = 240_000_000
    static let focusConvergeHold: UInt64 = 200_000_000
    static let focusLockHold: UInt64 = 450_000_000
    static let focusReleaseHold: UInt64 = 240_000_000
    static let focusHuntDuration: Double = 0.24
    static let focusConvergeDuration: Double = 0.24
    static let focusLockDuration: Double = 0.22
    static let focusReleaseDuration: Double = 0.24
}

/// The card's whole visual signature: a rectangular optical well with white
/// focus brackets, a subject inside it, and one lock indicator. It deliberately
/// contains no camera session, result state, or gesture — the enclosing Button
/// remains the one semantic action and the existing Pure Lens host owns every
/// camera, permission, and discovery concern after activation.
///
/// One derived pose drives every layer. `isAcquiring` is true while the card is
/// still resolving or while the finger is down, and false once focus is locked;
/// no second piece of state is created to stage the sequence, and Reduce Motion
/// pins the view to the locked pose permanently.
private struct HomePureLensReticle: View {
    let readinessResolved: Bool
    var size: CGFloat = HomePureLensMetrics.lensMarkSize

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.homePureLensIsPressed) private var isPressed

    var body: some View {
        ZStack {
            wellShape
                .fill(palette.chamberBackground)

            if !reduceTransparency {
                wellShape
                    .fill(
                        RadialGradient(
                            colors: [
                                palette.signal.opacity(
                                    colorScheme == .dark ? 0.36 : 0.28
                                ),
                                palette.signal.opacity(0),
                            ],
                            center: .center,
                            startRadius: 1,
                            endRadius: size * HomePureLensMetrics.reticleBloomRatio
                        )
                    )
                    .opacity(isAcquiring ? 0.52 : 1)
            }

            // The subject resolves from soft to sharp when focus locks.
            Image(systemName: "pawprint.fill")
                .font(.system(
                    size: size * HomePureLensMetrics.reticleSubjectRatio,
                    weight: .bold
                ))
                .foregroundStyle(palette.chamberContent)
                .blur(radius: subjectBlurRadius)
                .scaleEffect(subjectScale)

            // Brackets live inside the well so they read against the dark
            // optical field in both appearances instead of disappearing into
            // the light card surface.
            HomePureLensFocusCorners()
                .stroke(
                    palette.chamberContent.opacity(
                        contrast == .increased ? 1 : 0.82
                    ),
                    style: StrokeStyle(
                        lineWidth: contrast == .increased ? 2.6 : 1.8,
                        lineCap: .round,
                        lineJoin: .round
                    )
                )
                .padding(size * HomePureLensMetrics.reticleBracketInsetRatio)
                .scaleEffect(bracketScale)
                .opacity(bracketOpacity)
        }
        .frame(width: size, height: size)
        .clipShape(wellShape)
        .overlay(alignment: .topTrailing) { lockIndicator }
        .overlay {
            wellShape
                .strokeBorder(
                    palette.chamberContent.opacity(
                        contrast == .increased ? 0.52 : 0.22
                    ),
                    lineWidth: contrast == .increased ? 1.4 : 0.8
                )
        }
        .animation(rackAnimation, value: isAcquiring)
        .accessibilityHidden(true)
    }

    private var lockIndicator: some View {
        Circle()
            .fill(palette.signal)
            .frame(
                width: size * HomePureLensMetrics.reticleLockRatio,
                height: size * HomePureLensMetrics.reticleLockRatio
            )
            .overlay {
                Circle()
                    .strokeBorder(
                        palette.chamberContent.opacity(
                            contrast == .increased ? 1 : 0.85
                        ),
                        lineWidth: contrast == .increased ? 1.4 : 1
                    )
            }
            .scaleEffect(lockScale)
            .opacity(lockOpacity)
            .padding(size * HomePureLensMetrics.reticleLockInsetRatio)
    }

    private var wellShape: RoundedRectangle {
        RoundedRectangle(
            cornerRadius: HomePureLensMetrics.reticleWellCorner,
            style: .continuous
        )
    }

    // MARK: - Derived rack pose

    private var isAcquiring: Bool {
        guard !reduceMotion else { return false }
        return isPressed || !readinessResolved
    }

    private var rackAnimation: Animation? {
        guard !reduceMotion else { return nil }
        return .easeOut(
            duration: isAcquiring
                ? HomePureLensMetrics.rackOpenDuration
                : HomePureLensMetrics.rackLockDuration
        )
    }

    private var bracketScale: CGFloat {
        isAcquiring ? 1.08 : 1
    }

    private var bracketOpacity: Double {
        isAcquiring ? 0.62 : 1
    }

    private var subjectBlurRadius: CGFloat {
        isAcquiring ? 1.7 : 0
    }

    private var subjectScale: CGFloat {
        isAcquiring ? 0.94 : 1
    }

    private var lockScale: CGFloat {
        isAcquiring ? 0.80 : 1
    }

    private var lockOpacity: Double {
        isAcquiring ? 0.45 : 1
    }

    private var palette: HomePureLensPalette {
        HomePureLensPalette(
            colorScheme: colorScheme,
            reduceTransparency: reduceTransparency
        )
    }
}

private struct HomePureLensPalette {
    let colorScheme: ColorScheme
    let reduceTransparency: Bool

    private var isDark: Bool {
        colorScheme == .dark
    }

    var surfaceBase: Color {
        HomePureLensColors.surface
    }

    var surfaceWashOpacity: Double {
        isDark ? 0.16 : 0.64
    }

    var primaryText: Color {
        HomePureLensColors.primaryText
    }

    var secondaryText: Color {
        HomePureLensColors.secondaryText
    }

    var eyebrowText: Color {
        HomePureLensColors.signal
    }

    var signal: Color {
        HomePureLensColors.signal
    }

    var signalPressed: Color {
        HomePureLensColors.signalPressed
    }

    var chamberBackground: Color {
        isDark ? HomePureLensColors.surface : HomePureLensColors.primaryText
    }

    /// A neutral wash adds depth to the optical viewport in both appearances.
    var chamberSignalTint: Color {
        HomePureLensColors.signal.opacity(isDark ? 0.12 : 0.06)
    }

    var chamberContent: Color {
        isDark ? HomePureLensColors.primaryText : HomePureLensColors.surface
    }

    var actionSurface: Color {
        if reduceTransparency {
            return HomePureLensColors.surface
        }
        return HomePureLensColors.surface.opacity(isDark ? 0.82 : 0.72)
    }

    var divider: Color {
        HomePureLensColors.divider
    }

    func cardBorder(increasedContrast: Bool) -> Color {
        if increasedContrast {
            return HomePureLensColors.primaryText
        }
        return HomePureLensColors.divider
    }
}

private struct HomePureLensButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .environment(\.homePureLensIsPressed, configuration.isPressed)
            .scaleEffect(
                configuration.isPressed && !reduceMotion ? 0.992 : 1
            )
            .opacity(configuration.isPressed ? 0.965 : 1)
            .animation(
                reduceMotion
                    ? nil
                    : .easeOut(duration: configuration.isPressed ? 0.10 : 0.14),
                value: configuration.isPressed
            )
    }
}

private struct HomePureLensCardSurface: View {
    @Environment(\.homePureLensIsPressed) private var isPressed

    var body: some View {
        HomePureLensLivingSurface(
            cornerRadius: HomeVisualTokens.cardCorner,
            isPressed: isPressed,
            showsBorder: false
        )
        .accessibilityHidden(true)
    }
}

/// The instrument lane that replaced the footer CTA bar.
///
/// It carries three things and no surface of its own: a rail spanning the whole
/// inner width, three fixed scale stops engraved on it, and one travelling
/// focus index that rests beneath the reticle and sweeps toward the copy while
/// the press racks focus. The action title sits under the rail as a legend, so
/// the card no longer draws a filled circle and a chevron-in-a-circle competing
/// with its own press target.
private struct HomePureLensFocusDeck: View {
    let title: String
    let minimumHeight: CGFloat
    let readinessResolved: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.homePureLensIsPressed) private var isPressed
    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            focusRail
            legend
        }
        .padding(.horizontal, PPSpace.base)
        .padding(.top, PPSpace.xs)
        .padding(.bottom, PPSpace.base)
        .frame(
            maxWidth: .infinity,
            minHeight: minimumHeight,
            alignment: .leading
        )
    }

    /// The rail is the only place in the card where geometry is read, and it is
    /// a six-point band with three trivial children.
    private var focusRail: some View {
        GeometryReader { proxy in
            let width = proxy.size.width

            ZStack {
                Capsule()
                    .fill(railColor)
                    .frame(height: railHeight)

                ForEach(HomePureLensMetrics.focusStops, id: \.self) { stop in
                    Circle()
                        .fill(stopColor)
                        .frame(
                            width: HomePureLensMetrics.focusStopDiameter,
                            height: HomePureLensMetrics.focusStopDiameter
                        )
                        .offset(x: centeredOffset(forNormalized: stop, in: width))
                }

                Capsule()
                    .fill(isPressed ? palette.signalPressed : palette.signal)
                    .frame(
                        width: HomePureLensMetrics.focusIndexWidth,
                        height: indexHeight
                    )
                    .offset(x: indexOffset(in: width))
                    .opacity(readinessResolved ? 1 : 0)
                    .animation(indexAnimation, value: isAcquiring)
                    .animation(
                        reduceMotion
                            ? nil
                            : .easeOut(
                                duration: HomePureLensMetrics.readinessDuration
                            ),
                        value: readinessResolved
                    )
            }
            .frame(
                width: width,
                height: HomePureLensMetrics.focusRailBandHeight
            )
        }
        .frame(height: HomePureLensMetrics.focusRailBandHeight)
        .accessibilityHidden(true)
    }

    private var legend: some View {
        HStack(spacing: PPSpace.sm) {
            Image(systemName: "camera.fill")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(isPressed ? palette.signalPressed : palette.signal)
                .accessibilityHidden(true)

            Text(title)
                .font(HomeFont.bold(16))
                .foregroundStyle(palette.primaryText)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .layoutPriority(1)

            Spacer(minLength: legendTrailingGap)

            Image(systemName: "chevron.forward")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(palette.signal)
                .offset(x: forwardOffset)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(readinessResolved ? 1 : 0.78)
    }

    // MARK: - Derived rack pose

    /// The index shares the reticle's single derived pose rather than owning a
    /// second timeline, and Reduce Motion parks it at rest.
    private var isAcquiring: Bool {
        guard !reduceMotion else { return false }
        return isPressed
    }

    private var indexAnimation: Animation? {
        guard !reduceMotion else { return nil }
        return .easeOut(
            duration: isAcquiring
                ? HomePureLensMetrics.indexTravelDuration
                : HomePureLensMetrics.indexReturnDuration
        )
    }

    /// Rest is the trailing end of the rail, directly beneath the reticle.
    /// Acquiring travels to the leading end, so the sweep always runs from the
    /// lens toward the copy in both Arabic RTL and English LTR.
    private func indexOffset(in width: CGFloat) -> CGFloat {
        let usable = max(width, HomePureLensMetrics.focusIndexWidth)
        let half = HomePureLensMetrics.focusIndexWidth / 2
        let leadingCenter = half
        let trailingCenter = usable - half
        let center = isAcquiring ? leadingCenter : trailingCenter
        return mirrored(center - usable / 2)
    }

    private func centeredOffset(
        forNormalized position: CGFloat,
        in width: CGFloat
    ) -> CGFloat {
        mirrored((position - 0.5) * width)
    }

    private func mirrored(_ offset: CGFloat) -> CGFloat {
        layoutDirection == .rightToLeft ? -offset : offset
    }

    private var forwardOffset: CGFloat {
        guard isPressed, !reduceMotion, readinessResolved else { return 0 }
        return layoutDirection == .rightToLeft ? -2 : 2
    }

    private var railHeight: CGFloat {
        contrast == .increased
            ? HomePureLensMetrics.focusRailContrastHeight
            : HomePureLensMetrics.focusRailHeight
    }

    private var indexHeight: CGFloat {
        contrast == .increased
            ? HomePureLensMetrics.focusIndexContrastHeight
            : HomePureLensMetrics.focusIndexHeight
    }

    private var railColor: Color {
        contrast == .increased
            ? palette.primaryText.opacity(0.72)
            : palette.divider
    }

    private var stopColor: Color {
        palette.primaryText.opacity(contrast == .increased ? 0.55 : 0.24)
    }

    private var legendTrailingGap: CGFloat {
        dynamicTypeSize.isAccessibilitySize ? PPSpace.xs : PPSpace.sm
    }

    private var palette: HomePureLensPalette {
        HomePureLensPalette(
            colorScheme: colorScheme,
            reduceTransparency: reduceTransparency
        )
    }
}

/// The chamber dramatizes one autofocus cycle so the entry point reads as a
/// live instrument instead of a static illustration. No camera session is
/// started here: every layer is fixed paint moved only through opacity and
/// transform, and the cycle resolves fully to rest whenever motion is
/// suppressed, the scene leaves the foreground, or the card scrolls away.
private struct HomePureLensOpticalChamber: View {
    let readinessResolved: Bool
    let minimumHeight: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControlEnabled
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.scenePhase) private var scenePhase

    @State private var focusPhase: HomePureLensFocusPhase = .rest
    @State private var ambientBreath = false

    var body: some View {
        ZStack {
            Rectangle()
                .fill(palette.chamberBackground)

            Rectangle()
                .fill(palette.chamberSignalTint)

            // Depth-of-field bloom with ambient optical breathing
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            palette.signal.opacity(
                                reduceTransparency ? 0.38 : 0.28
                            ),
                            palette.signal.opacity(0),
                        ],
                        center: .center,
                        startRadius: 0,
                        endRadius: 68
                    )
                )
                .frame(width: 124, height: 124)
                .scaleEffect(focusWashScale * (ambientBreath ? 1.04 : 0.96))
                .opacity(
                    max(
                        focusWashOpacity,
                        ambientBreath
                            ? (reduceTransparency ? 0.16 : 0.10)
                            : 0.06
                    )
                )
                .allowsHitTesting(false)

            Circle()
                .strokeBorder(
                    palette.chamberContent.opacity(
                        reduceTransparency
                            ? 0.16
                            : HomePureLensMetrics.outerRingOpacity
                    ),
                    lineWidth: 1
                )
                .frame(width: 112, height: 112)
                .scaleEffect(focusFieldScale * (ambientBreath ? 1.01 : 0.99))

            Circle()
                .strokeBorder(
                    palette.signal.opacity(apertureRingOpacity),
                    lineWidth: apertureLineWidth
                )
                .frame(width: 72, height: 72)
                .scaleEffect(apertureScale * (ambientBreath ? 1.03 : 0.97))

            Circle()
                .fill(palette.chamberContent.opacity(
                    reduceTransparency ? 0.16 : 0.10
                ))
                .frame(width: 58, height: 58)
                .scaleEffect(apertureScale * (ambientBreath ? 1.02 : 0.98))

            // The subject resolves from soft to sharp on focus lock
            Image(systemName: "pawprint.fill")
                .font(.system(size: 27, weight: .bold))
                .foregroundStyle(palette.chamberContent)
                .blur(radius: subjectBlurRadius)
                .scaleEffect(subjectScale * (ambientBreath ? 1.01 : 0.99))

            // Optical laser scan pass travels across the focus box during hunt
            Capsule()
                .fill(
                    LinearGradient(
                        colors: [
                            palette.signal.opacity(0),
                            palette.signal.opacity(
                                reduceTransparency
                                    ? 0.66
                                    : HomePureLensMetrics.scanLineOpacity
                            ),
                            palette.signal.opacity(0),
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(height: HomePureLensMetrics.scanLineHeight)
                .padding(.horizontal, PPSpace.lg)
                .offset(y: scanSweepOffset)
                .opacity(scanSweepOpacity)
                .allowsHitTesting(false)

            HomePureLensFocusCorners()
                .stroke(
                    palette.chamberContent,
                    style: StrokeStyle(
                        lineWidth: contrast == .increased ? 3 : 2,
                        lineCap: .round,
                        lineJoin: .round
                    )
                )
                .padding(PPSpace.lg)
                .opacity(focusCornerOpacity)
                .scaleEffect(focusCornerScale * (ambientBreath ? 1.012 : 0.988))

            // Autofocus confirmation indicator dot
            Circle()
                .fill(palette.signal)
                .frame(width: contrast == .increased ? 10 : 8)
                .overlay {
                    Circle()
                        .strokeBorder(
                            palette.chamberContent,
                            lineWidth: contrast == .increased ? 2 : 1
                        )
                }
                .scaleEffect(indicatorScale * (ambientBreath ? 1.08 : 0.94))
                .opacity(indicatorOpacity)
                .offset(y: -48)
        }
        .frame(
            maxWidth: .infinity,
            minHeight: minimumHeight,
            maxHeight: .infinity
        )
        .clipped()
        .onAppear {
            if !reduceMotion {
                withAnimation(
                    .easeInOut(duration: 2.2)
                        .repeatForever(autoreverses: true)
                ) {
                    ambientBreath = true
                }
            }
        }
        .task(id: motionLoopID) {
            await runContinuousFocusCycle()
        }
        .onChange(of: scenePhase) { newPhase in
            if newPhase != .active {
                settleFocusWithoutAnimation()
            }
        }
        .onDisappear(perform: settleFocusWithoutAnimation)
        .accessibilityHidden(true)
    }

    // MARK: - Autofocus cycle

    /// Finite autofocus passes give the card an alive camera-specific cue.
    /// It repeats smoothly and holds at rest between optical sweeps.
    @MainActor
    private func runContinuousFocusCycle() async {
        settleFocusWithoutAnimation()
        guard !reduceMotion && scenePhase == .active else { return }

        defer { settleFocusWithoutAnimation() }

        while !Task.isCancelled && !reduceMotion && scenePhase == .active {
            // Initial rest breathing pause
            do {
                try await Task.sleep(nanoseconds: 1_200_000_000)
            } catch { return }

            guard !Task.isCancelled && !reduceMotion && scenePhase == .active else { return }

            // 1. Hunting phase: reticle expands, subject softens, scanline starts
            withAnimation(.easeInOut(duration: HomePureLensMetrics.focusHuntDuration)) {
                focusPhase = .hunting
            }
            do {
                try await Task.sleep(
                    nanoseconds: UInt64(HomePureLensMetrics.focusHuntDuration * 1_000_000_000)
                        + HomePureLensMetrics.focusHuntHold
                )
            } catch { return }

            guard !Task.isCancelled && !reduceMotion && scenePhase == .active else { return }

            // 2. Converging phase: reticle snaps inward, scanline passes center
            withAnimation(.easeInOut(duration: HomePureLensMetrics.focusConvergeDuration)) {
                focusPhase = .converging
            }
            do {
                try await Task.sleep(
                    nanoseconds: UInt64(HomePureLensMetrics.focusConvergeDuration * 1_000_000_000)
                        + HomePureLensMetrics.focusConvergeHold
                )
            } catch { return }

            guard !Task.isCancelled && !reduceMotion && scenePhase == .active else { return }

            // 3. Locked phase: subject snaps sharp, indicator dot pulses, green lock
            withAnimation(.spring(response: 0.26, dampingFraction: 0.65)) {
                focusPhase = .locked
            }
            do {
                try await Task.sleep(
                    nanoseconds: UInt64(HomePureLensMetrics.focusLockDuration * 1_000_000_000)
                        + HomePureLensMetrics.focusLockHold
                )
            } catch { return }

            guard !Task.isCancelled && !reduceMotion && scenePhase == .active else { return }

            // 4. Release to ambient rest
            withAnimation(.easeOut(duration: HomePureLensMetrics.focusReleaseDuration)) {
                focusPhase = .rest
            }

            // 5. Rest interval between repeating focus cycles (3.6s)
            do {
                try await Task.sleep(nanoseconds: 3_600_000_000)
            } catch { return }
        }
    }

    @MainActor
    private func settleFocusWithoutAnimation() {
        guard focusPhase != .rest else { return }
        var transaction = Transaction()
        transaction.animation = nil
        withTransaction(transaction) {
            focusPhase = .rest
        }
    }

    private var motionLoopID: Int {
        var hasher = Hasher()
        hasher.combine(reduceMotion)
        hasher.combine(scenePhase == .active)
        return hasher.finalize()
    }

    // MARK: - Phase-derived motion values

    private var focusCornerScale: CGFloat {
        switch focusPhase {
        case .rest: return 1
        case .hunting: return 1.055
        case .converging: return 0.972
        case .locked: return 0.992
        }
    }

    private var focusCornerOpacity: Double {
        switch focusPhase {
        case .rest: return 1
        case .hunting: return 0.62
        case .converging: return 0.9
        case .locked: return 1
        }
    }

    private var apertureScale: CGFloat {
        switch focusPhase {
        case .rest: return 1
        case .hunting: return 1.045
        case .converging: return 0.958
        case .locked: return 1
        }
    }

    private var apertureRingOpacity: Double {
        let base = reduceTransparency ? 0.60 : HomePureLensMetrics.apertureRingOpacity
        switch focusPhase {
        case .rest: return base
        case .hunting: return base * 0.72
        case .converging: return min(1, base * 1.14)
        case .locked: return min(1, base * 1.34)
        }
    }

    private var apertureLineWidth: CGFloat {
        let base: CGFloat = contrast == .increased ? 3 : 2
        return focusPhase == .locked ? base + 0.6 : base
    }

    private var subjectBlurRadius: CGFloat {
        switch focusPhase {
        case .rest: return 0
        case .hunting: return 1.9
        case .converging: return 0.7
        case .locked: return 0
        }
    }

    private var subjectScale: CGFloat {
        switch focusPhase {
        case .rest: return 1
        case .hunting: return 0.968
        case .converging: return 1.022
        case .locked: return 1
        }
    }

    private var focusFieldScale: CGFloat {
        switch focusPhase {
        case .rest: return 1
        case .hunting: return 1.018
        case .converging: return 1.006
        case .locked: return 1.012
        }
    }

    private var focusWashOpacity: Double {
        switch focusPhase {
        case .rest: return 0
        case .hunting: return 0.2
        case .converging: return 0.46
        case .locked: return 0.8
        }
    }

    private var focusWashScale: CGFloat {
        switch focusPhase {
        case .rest: return 0.92
        case .hunting: return 1.02
        case .converging: return 0.96
        case .locked: return 1.06
        }
    }

    private var scanSweepOffset: CGFloat {
        switch focusPhase {
        case .rest: return -54
        case .hunting: return -12
        case .converging: return 32
        case .locked: return 54
        }
    }

    private var scanSweepOpacity: Double {
        switch focusPhase {
        case .rest, .locked: return 0
        case .hunting: return 0.5
        case .converging: return 0.28
        }
    }

    private var indicatorScale: CGFloat {
        switch focusPhase {
        case .rest: return 1
        case .hunting: return 0.92
        case .converging: return 1
        case .locked: return 1.22
        }
    }

    private var indicatorOpacity: Double {
        switch focusPhase {
        case .rest: return 1
        case .hunting: return 0.55
        case .converging: return 0.8
        case .locked: return 1
        }
    }

    private var palette: HomePureLensPalette {
        HomePureLensPalette(
            colorScheme: colorScheme,
            reduceTransparency: reduceTransparency
        )
    }
}

/// Discrete autofocus beats. Naming the beats keeps every layer's motion
/// derived from one shared state instead of independent timers.
private enum HomePureLensFocusPhase: Equatable {
    case rest
    case hunting
    case converging
    case locked
}

private struct HomePureLensFocusCorners: Shape {
    func path(in rect: CGRect) -> Path {
        let segment = min(rect.width, rect.height) * 0.20
        var path = Path()

        path.move(to: CGPoint(x: rect.minX, y: rect.minY + segment))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX + segment, y: rect.minY))

        path.move(to: CGPoint(x: rect.maxX - segment, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + segment))

        path.move(to: CGPoint(x: rect.maxX, y: rect.maxY - segment))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - segment, y: rect.maxY))

        path.move(to: CGPoint(x: rect.minX + segment, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - segment))

        return path
    }
}

// MARK: - NextGen V6 Care-to-Listings Transition Architecture

struct HomeCareWaveTransitionShape: Shape {
    var isRightToLeft: Bool = false
    var waveDepth: CGFloat = 20.0

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let width = rect.width
        let height = rect.height
        let baseHeight = max(0, height - waveDepth)

        path.move(to: CGPoint(x: 0, y: 0))
        path.addLine(to: CGPoint(x: width, y: 0))
        path.addLine(to: CGPoint(x: width, y: baseHeight))

        if isRightToLeft {
            path.addCurve(
                to: CGPoint(x: 0, y: baseHeight),
                control1: CGPoint(x: width * 0.70, y: baseHeight + waveDepth * 1.1),
                control2: CGPoint(x: width * 0.30, y: baseHeight - waveDepth * 0.4)
            )
        } else {
            path.addCurve(
                to: CGPoint(x: 0, y: baseHeight),
                control1: CGPoint(x: width * 0.30, y: baseHeight + waveDepth * 1.1),
                control2: CGPoint(x: width * 0.70, y: baseHeight - waveDepth * 0.4)
            )
        }

        path.addLine(to: CGPoint(x: 0, y: 0))
        path.closeSubpath()
        return path
    }
}

struct HomeCareBandOrganicTransitionBackground: View {
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { _ in
            let isRTL = layoutDirection == .rightToLeft
            let isDark = colorScheme == .dark
            let bandColor = Color.homeSectionBand

            ZStack(alignment: .bottom) {
                // Main section band fill
                bandColor

                // Subtle ambient top entry feather
                LinearGradient(
                    colors: [
                        Color.homeCanvas.opacity(isDark ? 0.35 : 0.20),
                        Color.clear
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 24)
                .frame(maxHeight: .infinity, alignment: .top)

                // Organic Asymmetric Wave Tail
                HomeCareWaveTransitionShape(
                    isRightToLeft: isRTL,
                    waveDepth: 20
                )
                .fill(
                    LinearGradient(
                        colors: [
                            bandColor,
                            bandColor.opacity(0.85),
                            bandColor.opacity(0.40),
                            Color.clear
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(height: 36)
                .offset(y: 20)

                // Soft Dissolve Gradient blending into Canvas below
                LinearGradient(
                    colors: [
                        Color.clear,
                        Color.ppCareAccent.opacity(isDark ? 0.04 : 0.025),
                        Color.homeCanvas.opacity(isDark ? 0.65 : 0.50),
                        Color.homeCanvas
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 44)
                .offset(y: 24)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Companion shop window

@available(iOS 15.0, *)
struct HomeShopWindowAwning: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let cream = Color(hex: scheme == .dark ? 0xFFE2BD : 0xFFF5DC)
        let peach = Color(hex: scheme == .dark ? 0xE99372 : 0xF5AC88)
        HStack(spacing: 0) {
            ForEach(0..<13, id: \.self) { index in
                Scallop().fill(index.isMultiple(of: 2) ? cream : peach)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: PPSpace.xl)
        .shadow(color: Color(hex: 0xA4673B).opacity(0.10), radius: 1, y: 2)
        .transaction { $0.animation = nil }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The original 30 × 28 design reserves its last four units for the shadow.
    private struct Scallop: Shape {
        func path(in rect: CGRect) -> Path {
            var stripe = Path()
            stripe.move(to: .zero)
            stripe.addLine(to: CGPoint(x: 30, y: 0))
            stripe.addArc(center: CGPoint(x: 15, y: 9), radius: 15,
                          startAngle: .zero, endAngle: .degrees(180), clockwise: false)
            stripe.closeSubpath()
            let transform = CGAffineTransform(translationX: rect.minX, y: rect.minY)
                .scaledBy(x: rect.width / 30, y: rect.height / 28)
            return stripe.applying(transform)
        }
    }
}

@available(iOS 15.0, *)
struct HomeShopWindowArch: View {
    let motionAllowed: Bool

    var body: some View {
        ZStack {
            Canvas { context, size in
                let side = min(size.width, size.height)
                // Extend below the sill so only the upper corners curve.
                let rect = CGRect(x: side * 0.11, y: side * 0.21, width: side * 0.78, height: side * 1.6)
                let arch = Path(roundedRect: rect, cornerRadius: rect.width / 2)
                let stitch = Path(roundedRect: rect.insetBy(dx: -5, dy: -5), cornerRadius: rect.width / 2 + 5)
                let light = Gradient(colors: [Color(hex: 0xF9B462).opacity(0.53), Color(hex: 0xF7C77D).opacity(0.15)])
                context.fill(arch, with: .linearGradient(light, startPoint: rect.origin, endPoint: CGPoint(x: 0, y: side)))
                context.stroke(arch, with: .color(Color(hex: 0xFFF7D5).opacity(0.31)), lineWidth: 2)
                context.stroke(stitch, with: .color(Color(hex: 0xB26C47).opacity(0.32)),
                               style: StrokeStyle(lineWidth: 1, lineCap: .round, dash: [2, 3]))
            }
            HomeShopWindowSparkles(motionAllowed: motionAllowed)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Only these two symbols change. The arch and the pet portrait stay still.
@available(iOS 15.0, *)
private struct HomeShopWindowSparkles: View {
    let motionAllowed: Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
    @State private var isInViewport = false
    @State private var lit: Side?

    private enum Side { case leading, trailing }

    private var canTwinkle: Bool {
        motionAllowed && isInViewport && !reduceMotion && !lowPowerMode
    }

    var body: some View {
        ZStack {
            Image(systemName: "sparkles")
                .font(.system(size: 21))
                .foregroundStyle(Color(hex: scheme == .dark ? 0xFFCE90 : 0xD89952))
                .scaleEffect(lit == .trailing ? 1.16 : 1)
                .rotationEffect(.degrees(lit == .trailing ? 8 : 0))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .padding(.trailing, 12).padding(.top, 23)
            Image(systemName: "sparkles")
                .font(.system(size: 14))
                .foregroundStyle(Color(hex: scheme == .dark ? 0xFFACC2 : 0xBC204A))
                .scaleEffect(lit == .leading ? 1.20 : 1)
                .rotationEffect(.degrees(lit == .leading ? -9 : 0))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.leading, 11).padding(.top, 32)
        }
        .modifier(HomeMotionVisibility(isInViewport: $isInViewport))
        .onAppear { lowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled }
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
            lowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        .task(id: canTwinkle) {
            guard canTwinkle else {
                reset()
                return
            }
            await twinkle()
        }
        .onDisappear(perform: reset)
    }

    @MainActor
    private func twinkle() async {
        do {
            try await Task.sleep(nanoseconds: 280_000_000)
            while !Task.isCancelled && canTwinkle {
                withAnimation(.easeOut(duration: 0.26)) { lit = .trailing }
                try await Task.sleep(nanoseconds: 310_000_000)
                withAnimation(.easeInOut(duration: 0.32)) { lit = .leading }
                try await Task.sleep(nanoseconds: 360_000_000)
                withAnimation(.easeOut(duration: 0.34)) { lit = nil }
                try await Task.sleep(nanoseconds: 3_600_000_000)
            }
        } catch {
            // A changed task ID or disappearance owns the return to rest.
            return
        }
    }

    private func reset() {
        guard lit != nil else { return }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) { lit = nil }
    }
}
