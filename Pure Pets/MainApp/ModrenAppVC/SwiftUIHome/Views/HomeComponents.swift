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
    static let heroTopBreezeSpacing = PPSpace.sm
    static let minimumTouchTarget: CGFloat = 44
    /// The shared Home marketplace shelf is compact and proportional.
    static let universalCardHeight: CGFloat = 276
    static let universalAdsCardHeight: CGFloat = 244

    // Shared surfaces
    static let cardCorner: CGFloat = 20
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
        return Color(uiColor: .separator).opacity(colorScheme == .dark ? 0.45 : 0.24)
    }

    static func cardBorderWidth(contrast: ColorSchemeContrast) -> CGFloat {
        contrast == .increased ? 1.5 : 0.75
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
    /// Resolved by `PPHomePresentationResolver`. `spotlight` gives search its own
    /// full-width lane in the command surface instead of a separate Home row.
    var searchProminence: PPHomeSearchProminence = .compact
    var customAccent: Color? = nil
    let searchAction: () -> Void
    let cartAction: () -> Void
    let locationAction: () -> Void
    var novaAction: (() -> Void)?
    var searchDestinationAction: ((HomePriorityAction) -> Void)? = nil

    private var resolvedAccentText: Color {
        customAccent ?? Color.ppAccentText
    }

    private var resolvedAccentBrand: Color {
        customAccent ?? Color.homeBrand
    }

    private var resolvedCartBadgeColor: Color {
        customAccent ?? Color.ppPrimary
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .body) private var commandControlHeight: CGFloat = 48

    private var showsLocationLane: Bool {
        state.config.titleViewMode == "location"
    }

    private var showsNova: Bool {
        !PPHomePresentationFlags.hidesNovaInCommandSurface
            && state.config.novaFloatingVisible
            && novaAction != nil
    }

    /// Search earns its own lane when the Console enables spotlight search or
    /// when accessibility text needs a calm vertical reflow.
    private var usesStackedSearchLane: Bool {
        showsLocationLane
            && (searchProminence == .spotlight || dynamicTypeSize.isAccessibilitySize)
    }

    var body: some View {
        commandContainer
            .padding(.horizontal, HomeVisualTokens.contentHorizontalMargin + 1)
            .padding(.vertical, PPSpace.sm)
            .background(alignment: .bottom) {
                HomeTopFadeBackdrop(contrast: contrast)
                    .frame(height: HomeVisualTokens.stickyChromeBackdropHeight)
                    .ignoresSafeArea(edges: .top)
            }
            .environment(
                \.layoutDirection,
                state.isRightToLeft ? .rightToLeft : .leftToRight
            )
    }

    /// The command surface is one unified pill. Its child buttons retain
    /// independent actions and semantics without drawing separate glass islands.
    private var commandContainer: some View {
        commandContent
            .background(Color.homeSurface, in: commandPillShape)
            .overlay {
                commandPillShape.strokeBorder(
                    HomeVisualTokens.cardBorder(colorScheme: colorScheme, contrast: contrast),
                    lineWidth: HomeVisualTokens.cardBorderWidth(contrast: contrast)
                )
                .allowsHitTesting(false)
            }
    }

    /// One capsule whose primary purpose is search, so search leads the pill in
    /// every mode. Location rides as an icon-only context button beside it,
    /// Nova and the cart form the trailing cluster, and every control keeps its
    /// own action and accessibility identity inside the same surface. In the
    /// stacked accessibility lane search owns the first row and location keeps
    /// its full text treatment, because icon-only has no place at AX sizes.
    @ViewBuilder
    private var commandContent: some View {
        if usesStackedSearchLane {
            VStack(spacing: PPSpace.sm) {
                HStack(spacing: PPSpace.sm) {
                    searchField
                    novaButton
                }
                HStack(spacing: PPSpace.md) {
                    locationButton
                    cartButtonWithTrailingRoom
                }
            }
        } else {
            HStack(spacing: PPSpace.sm) {
                searchField
                if showsLocationLane {
                    locationIconButton
                }
                if showsNova {
                    novaButton
                }
                commandVerticalSeparator
                cartButtonWithTrailingRoom
            }
        }
    }

    /// Same lane pattern as search: an accent symbol, the live value, and a
    /// semantic-trailing disclosure on one token surface with one border rule.
    private var locationButton: some View {
        Button(action: locationAction) {
            HStack(spacing: PPSpace.md) {
                Image(systemName: "location.fill")
                    .font(
                        .system(
                            size: 16,
                            weight: HomeVisualTokens.commandIconWeight
                        )
                    )
                    .foregroundStyle(resolvedAccentText)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 1) {
                    Text(HomeModelAdapter.localized(
                        "home_pulse_location_context",
                        fallback: "Your area"
                    ))
                    .font(HomeFont.caption2())
                    .foregroundStyle(Color.homeTextSecondary)
                    .lineLimit(1)

                    Text(locationTitle)
                        .font(HomeFont.bold(15))
                        .foregroundStyle(Color.homeTextPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "chevron.down")
                    .font(
                        .system(
                            size: 11,
                            weight: HomeVisualTokens.commandIconWeight
                        )
                    )
                    .foregroundStyle(Color.homeTextSecondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, PPSpace.base)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: resolvedControlHeight)
            .contentShape(HomeCommandBar.controlShape)
        }
        .buttonStyle(commandButtonStyle)
        .accessibilityLabel(HomeModelAdapter.localized(
            "home_pulse_location_context",
            fallback: "Your area"
        ))
        .accessibilityValue(locationTitle)
    }

    /// Icon-only location context for the single-lane capsule: the pin on its
    /// soft accent seat, with the live area name carried by the accessibility
    /// value instead of visible text, so search keeps the dominant share.
    private var locationIconButton: some View {
        Button(action: locationAction) {
            Image(systemName: "location.fill")
                .font(
                    .system(
                        size: 14,
                        weight: HomeVisualTokens.commandIconWeight
                    )
                )
                .foregroundStyle(resolvedAccentText)
                .frame(width: 28, height: 28)
                .background(
                    resolvedAccentText.opacity(
                        contrast == .increased
                            ? 0.24
                            : HomeVisualTokens.reducedPaleTintOpacity(
                                colorScheme == .dark ? 0.18 : 0.11
                            )
                    ),
                    in: Circle()
                )
                .frame(width: 40, height: 40)
                .contentShape(Circle())
        }
        .buttonStyle(commandButtonStyle)
        .accessibilityLabel(HomeModelAdapter.localized(
            "home_pulse_location_context",
            fallback: "Your area"
        ))
        .accessibilityValue(locationTitle)
    }

    @ViewBuilder
    private var novaButton: some View {
        if showsNova, let novaAction {
            Button(action: novaAction) {
                HomeHeaderSparkleMotion()
            }
            .buttonStyle(.plain)
            .frame(minWidth: 44, minHeight: 44)
            .accessibilityLabel(HomeModelAdapter.localized(
                "nova_empty_title",
                fallback: "Ask Nova"
            ))
            .accessibilityHint(HomeModelAdapter.localized(
                "nova_empty_subtitle",
                fallback: "Smart shopping assistant from Pure Pets"
            ))
        }
    }

    private var locationTitle: String {
        let area = state.location.areaName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !area.isEmpty {
            return area
        }
        switch state.location.presentation {
        case .loading:
            return HomeModelAdapter.localized("Loading...", fallback: "Loading")
        case .denied, .restricted:
            return HomeModelAdapter.localized(
                "Location permission denied",
                fallback: "Location unavailable"
            )
        case .notDetermined, .ready, .failed:
            return HomeModelAdapter.localized(
                "Select your location",
                fallback: "Choose an area"
            )
        }
    }

    /// Search and category browsing are separate native controls. A normal tap
    /// always searches; destination access never depends on a long press.
    private var searchField: some View {
        HStack(spacing: 0) {
            Button(action: searchAction) {
                HStack(spacing: PPSpace.sm) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(Color.homeTextPrimary)
                        .frame(width: 30, height: 30)
                        .accessibilityHidden(true)
                    HomeUniversalSearchPrompt()
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, PPSpace.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(minHeight: resolvedControlHeight)
                .contentShape(Rectangle())
            }
            .buttonStyle(commandButtonStyle)
            .accessibilityLabel(HomeModelAdapter.localized("home_pulse_search_a11y", fallback: "Search Pure Pets"))
            .accessibilityHint(HomeModelAdapter.localized("home_search_direct_hint", fallback: "Search products, pets and services"))
            .accessibilityIdentifier("home.search.open")

            if let searchDestinationAction {
                Menu {
                    ForEach(state.priorityActions.filter { $0.destination != .petProfile }) { destination in
                        Button { searchDestinationAction(destination) } label: {
                            Label(destination.title, systemImage: destination.destination == .food ? "carrot" : destination.systemImage)
                        }
                    }
                } label: {
                    Image(systemName: "square.grid.2x2")
                        .font(.system(size: 16, weight: .regular))
                        .foregroundStyle(Color.homeTextSecondary)
                        .frame(width: 44, height: max(44, resolvedControlHeight))
                        .contentShape(Rectangle())
                }
                .buttonStyle(commandButtonStyle)
                .accessibilityLabel(HomeModelAdapter.localized("home_search_destinations", fallback: "Browse Pure Pets destinations"))
                .accessibilityIdentifier("home.search.destinations")
            }
        }
    }

    /// Legacy default used only by the optional Nova glyph owner. The visible
    /// location, search, and cart controls use `resolvedControlHeight`.
    static let controlSide: CGFloat = 52

    static var controlShape: Capsule {
        Capsule(style: .continuous)
    }

    private var commandPillShape: RoundedRectangle {
        RoundedRectangle(
            cornerRadius: HomeVisualTokens.commandPillCorner,
            style: .continuous
        )
    }

    private var commandTint: Color {
        Color.white.opacity(colorScheme == .dark ? 0.08 : 0.035)
    }

    private var commandBorder: Color {
        resolvedAccentBrand.opacity(
            contrast == .increased
                ? 0.5
                : (colorScheme == .dark ? 0.22 : 0.10)
        )
    }

    /// The soft accent seat for the search glyph: the capsule's purpose reads
    /// before the first suggestion word, in light, dark, and Increased Contrast.
    private var searchKeyTint: Color {
        resolvedAccentText.opacity(
            contrast == .increased
                ? 0.26
                : HomeVisualTokens.reducedPaleTintOpacity(
                    colorScheme == .dark ? 0.20 : 0.12
                )
        )
    }

    private var resolvedControlHeight: CGFloat {
        let maximum: CGFloat = dynamicTypeSize.isAccessibilitySize ? 64 : 54
        return min(max(commandControlHeight + 2, 50), maximum)
    }

    private var commandSeparatorColor: Color {
        commandBorder.opacity(
            contrast == .increased ? 1 : HomeVisualTokens.commandDividerOpacity
        )
    }

    private var commandVerticalSeparator: some View {
        Capsule()
            .fill(
                LinearGradient(
                    stops: [
                        .init(color: commandBorder.opacity(0), location: 0),
                        .init(color: commandSeparatorColor, location: 0.28),
                        .init(color: commandSeparatorColor, location: 0.72),
                        .init(color: commandBorder.opacity(0), location: 1)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .frame(
                width: contrast == .increased ? 1.5 : 1,
                height: max(
                    PPSpace.xl,
                    resolvedControlHeight - PPSpace.md
                )
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private var cartButtonWithTrailingRoom: some View {
        cartButton
            .padding(.trailing, PPSpace.xs + PPSpace.xxs)
    }

    private var commandButtonStyle: HomeCommandButtonStyle {
        HomeCommandButtonStyle(reduceMotion: reduceMotion)
    }

    private func fallbackCommandPill<Content: View>(
        _ content: Content
    ) -> some View {
        content
            .background {
                if reduceTransparency {
                    commandPillShape.fill(Color.homeSurface)
                } else {
                    commandPillShape
                        .fill(.ultraThinMaterial)
                        .overlay {
                            commandPillShape.fill(commandTint)
                        }
                }
            }
            .overlay {
                commandPillShape.stroke(
                    commandBorder,
                    lineWidth: contrast == .increased ? 1.5 : 1
                )
            }
    }

    private struct HomeCommandButtonStyle: ButtonStyle {
        let reduceMotion: Bool

        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .scaleEffect(
                    configuration.isPressed
                        && !reduceMotion
                        ? 0.986
                        : 1
                )
                .opacity(configuration.isPressed ? 0.88 : 1)
                .animation(
                    reduceMotion
                        ? nil
                        : .easeOut(duration: 0.16),
                    value: configuration.isPressed
                )
        }
    }

@available(iOS 15.0, *)
private struct SearchSuggestion: Identifiable {
    let id: String
    let text: String
}

@available(iOS 15.0, *)
struct HomeUniversalSearchPrompt: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(HomeModelAdapter.localized("home_universal_search_placeholder", fallback: "Search Pure Pets"))
                .font(HomeFont.medium(16))
                .foregroundStyle(Color.homeTextPrimary)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                .fixedSize(horizontal: false, vertical: true)
            if !dynamicTypeSize.isAccessibilitySize {
                Text(HomeModelAdapter.localized("home_universal_search_scope", fallback: "Products, pets and services"))
                    .font(HomeFont.regular(11))
                    .foregroundStyle(Color.homeTextSecondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, PPSpace.xs)
        .frame(maxWidth: .infinity, alignment: .leading)
        .multilineTextAlignment(.leading)
        .accessibilityHidden(true)
    }
}

    /// Redesigned onto the command-surface vocabulary. The glyph stays neutral so
    /// brand colour is spent only on the badge, which is the one meaningful
    /// priority signal here. Count is also exposed as an accessibility value, so
    /// the state never depends on the badge alone.
    private var cartButton: some View {
        Button(action: cartAction) {
            Image(systemName: "cart.fill")
                .font(
                    .system(
                        size: 17,
                        weight: HomeVisualTokens.commandIconWeight
                    )
                )
                .foregroundStyle(Color.ppTextPrimary)
                .frame(
                    width: resolvedControlHeight,
                    height: resolvedControlHeight
                )
                .contentShape(HomeCommandBar.controlShape)
                .overlay(alignment: .topTrailing) {
                if state.cartCount > 0 {
                    Text(state.cartCount > 99 ? "99+" : "\(state.cartCount)")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, state.cartCount > 9 ? 5 : 0)
                        .frame(minWidth: 20, minHeight: 20)
                        .background(resolvedCartBadgeColor, in: Capsule())
                        .overlay {
                            Capsule().stroke(Color.homeSurface, lineWidth: 2)
                        }
                        .padding(.top, PPSpace.xs)
                        .padding(.trailing, PPSpace.xs)
                        .accessibilityHidden(true)
                }
            }
            .frame(
                width: resolvedControlHeight,
                height: resolvedControlHeight
            )
            .contentShape(HomeCommandBar.controlShape)
        }
        .buttonStyle(commandButtonStyle)
        .accessibilityLabel(
            HomeModelAdapter.localized(
                "home_pulse_cart_a11y",
                fallback: "Cart"
            )
        )
        .accessibilityValue(
            String(
                format: HomeModelAdapter.localized(
                    "home_pulse_cart_count_a11y",
                    fallback: "%d items"
                ),
                state.cartCount
            )
        )
    }

}

private struct HomeTopFadeBackdrop: View {
    let contrast: ColorSchemeContrast

    var body: some View {
        Color.homeCanvas
            .opacity(contrast == .increased ? 1 : 0.98)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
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
/// Profile and context switching are distinct native controls. The real pet
/// portrait anchors the shared hero surface; category art remains discovery art.
struct HomeHeroPetContext: View {
    let pets: [HomePetModel]
    let selectedPet: HomePetModel?
    let detail: String
    var accent: UIColor = .ppPrimary
    let onSelect: (HomePetModel) -> Void
    let onEdit: () -> Void
    let onOpenProfiles: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    private var categoryColor: UIColor {
        HomeHeroV2Palette.sourceAccent(accent, traits: UITraitCollection(
            userInterfaceStyle: colorScheme == .dark ? .dark : .light
        ))
    }

    private var accentText: Color {
        Color(uiColor: HomeHeroV2Palette.identityAccent(categoryColor, traits: UITraitCollection(
            userInterfaceStyle: colorScheme == .dark ? .dark : .light
        ), on: switchSurfaceColor, increasedContrast: contrast == .increased))
    }

    private var switchSurfaceColor: UIColor {
        let traits = UITraitCollection(userInterfaceStyle: colorScheme == .dark ? .dark : .light)
        return HomeHeroV2Palette.blend(
            categoryColor,
            with: UIColor(Color.homeSurface).resolvedColor(with: traits),
            ratio: colorScheme == .dark ? 0.16 : 0.07
        )
    }

    private var switchSurface: Color {
        Color(uiColor: switchSurfaceColor)
    }

    var body: some View {
        Group {
            if let pet = selectedPet {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: PPSpace.sm) {
                        profileButton(pet)
                        switchMenu(pet)
                    }
                } else {
                    HStack(spacing: PPSpace.sm) {
                        profileButton(pet)
                        switchMenu(pet)
                    }
                }
            } else {
                Button(action: onOpenProfiles) {
                    identityLabel(pet: nil)
                }
                .buttonStyle(HomeCardPressStyle())
                .accessibilityLabel(HomeModelAdapter.localized("home_context_add_pet", fallback: "Add your companion"))
                .accessibilityHint(HomeModelAdapter.localized("home_pet_context_browse", fallback: "Select a pet to browse its category"))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home.hero.petContext")
    }

    private func profileButton(_ pet: HomePetModel) -> some View {
        Button(action: onEdit) {
            identityLabel(pet: pet)
        }
        .buttonStyle(HomeCardPressStyle())
        .accessibilityLabel(String(format: HomeModelAdapter.localized("home_companion_open_profile_format", fallback: "Open %@’s profile"), displayName(pet)))
        .accessibilityValue(detail)
        .accessibilityIdentifier("home.hero.openPetProfile")
    }

    private func switchMenu(_ pet: HomePetModel) -> some View {
        Menu {
            ForEach(pets) { candidate in
                Button { onSelect(candidate) } label: {
                    Label(displayName(candidate), systemImage: candidate.id == pet.id ? "checkmark" : "pawprint")
                }
            }
            Divider()
            Button(action: onOpenProfiles) {
                Label(HomeModelAdapter.localized("home_context_manage_pets", fallback: "Manage companions"), systemImage: "pawprint")
            }
        } label: {
            HStack(spacing: PPSpace.xs) {
                Text(HomeModelAdapter.localized("home_companion_switch", fallback: "Switch"))
                    .font(HomeFont.medium(13))
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .medium))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(accentText)
            .padding(.horizontal, PPSpace.sm)
            .frame(minWidth: 44, minHeight: 44)
            .background(switchSurface, in: RoundedRectangle(cornerRadius: HomeVisualTokens.primaryActionCorner, style: .continuous))
            .contentShape(Rectangle())
        }
        .accessibilityLabel(HomeModelAdapter.localized("home_companion_switch_a11y", fallback: "Change Home’s companion"))
        .accessibilityValue(displayName(pet))
        .accessibilityHint(detail)
        .accessibilityIdentifier("home.hero.switchPet")
    }

    private func identityLabel(pet: HomePetModel?) -> some View {
        HStack(spacing: PPSpace.sm) {
            HomeRemoteImage(urlString: pet?.imageURL,
                            placeholder: UIImage(named: "petpaw") ?? UIImage(systemName: "pawprint.fill"),
                            contentMode: .scaleAspectFill,
                            cacheKey: pet?.id,
                            displaySize: CGSize(width: 44, height: 44))
                .foregroundStyle(accentText)
                .frame(width: 44, height: 44)
                .background(switchSurface, in: RoundedRectangle(cornerRadius: HomeVisualTokens.primaryActionCorner, style: .continuous))
                .clipShape(RoundedRectangle(cornerRadius: HomeVisualTokens.primaryActionCorner, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: HomeVisualTokens.primaryActionCorner, style: .continuous)
                        .strokeBorder(Color(uiColor: categoryColor).opacity(0.35), lineWidth: 1)
                        .allowsHitTesting(false)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: PPSpace.xs) {
                    Text(pet.map(displayName) ?? HomeModelAdapter.localized("home_context_add_pet", fallback: "Add your companion"))
                        .font(HomeFont.bold(16))
                    Image(systemName: pet == nil ? "plus" : "chevron.forward")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(accentText)
                        .accessibilityHidden(true)
                }
                .foregroundStyle(Color.homeTextPrimary)
                Text(profileDetail(pet))
                    .font(HomeFont.regular(12))
                    .foregroundStyle(Color.homeTextSecondary)
            }
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, minHeight: HomeVisualTokens.minimumTouchTarget, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
    }

    private func profileDetail(_ pet: HomePetModel?) -> String {
        guard let pet else {
            return HomeModelAdapter.localized("home_companion_add_detail", fallback: "A place for their profile and everyday care")
        }
        let category = pet.breedOrCategory.trimmingCharacters(in: .whitespacesAndNewlines)
        let action = HomeModelAdapter.localized("home_pet_profile_open_cta", fallback: "Open pet profile")
        return category.isEmpty ? action : HomeModelAdapter.isolated(category)
    }

    private func displayName(_ pet: HomePetModel) -> String {
        let name = pet.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return HomeModelAdapter.isolated(name.isEmpty ? HomeModelAdapter.localized("pet_name_placeholder", fallback: "Pet name") : name)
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
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @FocusState private var isFocused: Bool

    private let shape = RoundedRectangle(
        cornerRadius: PPCorner.medium,
        style: .continuous
    )

    var body: some View {
        Button(action: action) {
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    expandedIdentity
                } else {
                    compactIdentity
                }
            }
            .background(Color.ppForeground, in: shape)
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(borderColor, lineWidth: borderWidth)
                    .allowsHitTesting(false)
            }
            .overlay {
                if isFocused {
                    shape.strokeBorder(
                        Color.ppPrimary,
                        lineWidth: contrast == .increased ? 3 : 2.4
                    )
                    .allowsHitTesting(false)
                }
            }
            .shadow(
                color: cardShadowColor,
                radius: PPShadow.subtle.radius,
                x: 0,
                y: PPShadow.subtle.y
            )
            .contentShape(shape)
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

    // Keep identity and action together; no fixed-height footer or empty
    // middle is needed for a compact Home context control.
    private var compactIdentity: some View {
        HStack(alignment: .center, spacing: PPSpace.md) {
            portrait

            copyStack
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(PPSpace.md)
        .frame(width: compactWidth)
        .frame(minHeight: compactMinimumHeight)
    }

    // At accessibility sizes the rail becomes a vertical list and the card
    // grows with its content instead of clipping names or status.
    private var expandedIdentity: some View {
        HStack(alignment: .top, spacing: PPSpace.md) {
            portrait

            copyStack
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(PPSpace.md)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var copyStack: some View {
        VStack(alignment: .leading, spacing: PPSpace.xxs) {
            Text(displayName)
                .font(HomeFont.headline())
                .foregroundStyle(Color.ppTextPrimary)
                .multilineTextAlignment(.leading)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

            if let petContext {
                Text(petContext)
                    .font(HomeFont.caption1())
                    .foregroundStyle(Color.ppTextSecondary)
                    .multilineTextAlignment(.leading)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            statusRow
                .padding(.top, PPSpace.xs)
        }
    }

    @ViewBuilder
    private var statusRow: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: PPSpace.xs) {
                selectionStatus
                if pet.isDefault {
                    defaultStatus
                }
            }
        } else {
            HStack(spacing: PPSpace.sm) {
                selectionStatus
                    .layoutPriority(1)
                if pet.isDefault {
                    defaultStatus
                }
            }
        }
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
            .font(HomeFont.bold(11))
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
            .minimumScaleFactor(0.8)

            Image(systemName: "chevron.forward")
                .font(.system(size: 8, weight: .bold))
                .flipsForRightToLeftLayoutDirection(true)
        }
        .foregroundStyle(
            selected
                ? (contrast == .increased ? Color.ppTextPrimary : Color.ppAccentText)
                : Color.ppTextSecondary
        )
    }

    private var defaultStatus: some View {
        HStack(spacing: PPSpace.xs) {
            Image(systemName: "star.fill")
                .font(.system(size: 9, weight: .semibold))

            Text(HomeModelAdapter.localized("Default", fallback: "Default"))
                .font(HomeFont.caption2())
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                .minimumScaleFactor(0.8)
        }
        .foregroundStyle(Color.ppTextSecondary)
    }

    private var portrait: some View {
        portraitContent
            .frame(width: portraitSize, height: portraitSize)
            .background(Color.ppSecondarySurface)
            .clipShape(
                RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous)
            )
            .overlay(alignment: .bottomTrailing) {
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 8, weight: .heavy))
                        .foregroundStyle(Color.white)
                        .frame(width: PPSpace.base, height: PPSpace.base)
                        .background(Color.ppPrimary, in: Circle())
                        .overlay {
                            Circle().strokeBorder(Color.ppForeground, lineWidth: 2)
                        }
                        .offset(y: PPSpace.xxs)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var portraitContent: some View {
        if let imageURL = normalizedImageURL {
            HomeRemoteImage(
                urlString: imageURL,
                placeholder: UIImage(named: "petcare_placeholder"),
                contentMode: .scaleAspectFill,
                cacheKey: pet.id,
                displaySize: CGSize(width: portraitSize, height: portraitSize)
            )
        } else {
            HomeGeneratedPetAvatar(
                name: displayName,
                accent: selected ? Color.ppPrimary : Color.ppTextTertiary
            )
        }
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
            ? Color.ppPrimary.opacity(0.22)
            : Color.ppBorder.opacity(0.65)
    }

    private var borderWidth: CGFloat {
        contrast == .increased ? 1.5 : 0.8
    }

    private var compactMinimumHeight: CGFloat {
        dynamicTypeSize >= .xxxLarge ? 96 : 84
    }

    private var portraitSize: CGFloat {
        dynamicTypeSize.isAccessibilitySize ? 48 : 56
    }

    private var compactWidth: CGFloat {
        if dynamicTypeSize >= .xxxLarge || horizontalSizeClass == .regular {
            return 304
        }
        return 280
    }

    private var cardShadowColor: Color {
        colorScheme == .dark || contrast == .increased
            ? .clear
            : PPShadow.subtle.color
    }

    private var selectionAnimation: Animation {
        reduceMotion
            ? .easeOut(duration: 0.16)
            : .spring(
                response: 0.36,
                dampingFraction: 0.88,
                blendDuration: 0.08
            )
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
                placeholder: UIImage(named: "petcare_placeholder"),
                contentMode: .scaleAspectFill,
                cacheKey: pet.id,
                displaySize: CGSize(width: 68, height: 68)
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
            cornerRadius: HomeVisualTokens.compactCardCorner,
            topTrailingDelta: 12,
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
                    animationEnabled: !reduceMotion,
                    shape: .rounded,
                    cornerRadius: HomeVisualTokens.compactCardCorner,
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
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func startHaloBreath() {
        guard !reduceMotion,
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
                playbackEnabled: true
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
                    cornerRadius: HomeVisualTokens.iconContainerCorner,
                    style: .continuous
                )
            )
            .overlay {
                RoundedRectangle(
                    cornerRadius: HomeVisualTokens.iconContainerCorner,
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
            cornerRadius: HomeVisualTokens.compactCardCorner,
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
                    cornerRadius: HomeVisualTokens.iconContainerCorner,
                    style: .continuous
                )
            )
            .overlay {
                RoundedRectangle(
                    cornerRadius: HomeVisualTokens.iconContainerCorner,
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

// MARK: - Home Categories Strip (Living Habitat Ribbon with Brand Typography)

@available(iOS 15.0, *)
struct HomeCategoriesStripView: View {
    let categories: [HomeCategoryModel]
    let selectedCategoryID: Int?
    let accent: Color?
    let isRightToLeft: Bool
    let reduceMotion: Bool
    let onSelect: (HomeCategoryModel?) -> Void
    var accessibilityPrefix = "home.mainKind"

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControlEnabled
    @ScaledMetric(relativeTo: .subheadline) private var railHeight: CGFloat = 48
    @Namespace private var focusNamespace

    private var motionIsDisabled: Bool {
        reduceMotion || voiceOverEnabled || switchControlEnabled
    }

    private var selectionAnimation: Animation? {
        motionIsDisabled ? nil : .easeInOut(duration: 0.28)
    }

    private var effectiveAccent: Color {
        return accent ?? .ppPrimary
    }

    private var resolvedSelectedID: Int? {
        categories.contains { HomeModelAdapter.mainKindID($0.raw) == selectedCategoryID }
            ? selectedCategoryID : nil
    }

    private var selectedScrollID: String {
        categories.first { HomeModelAdapter.mainKindID($0.raw) == resolvedSelectedID }
            .map { "cat-strip-\($0.id)" } ?? "cat-strip-all"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(HomeModelAdapter.localized("home_browse_by_category", fallback: "Browse by category"))
                .font(HomeFont.medium(14))
                .foregroundStyle(Color.homeTextSecondary)
                .padding(.horizontal, HomeVisualTokens.contentHorizontalMargin)
                .padding(.bottom, PPSpace.xs)
                .accessibilityAddTraits(.isHeader)

            ScrollViewReader { proxy in
                speciesRail
                    .onAppear { scrollToSelection(proxy, animated: false) }
                    .onChange(of: selectedCategoryID) { _ in
                        scrollToSelection(proxy, animated: true)
                    }
                    .onChange(of: categories.map(\.id)) { _ in
                        scrollToSelection(proxy, animated: false)
                    }
                    .onChange(of: dynamicTypeSize) { _ in
                        scrollToSelection(proxy, animated: false)
                    }
                    .onChange(of: isRightToLeft) { _ in
                        scrollToSelection(proxy, animated: false)
                    }
            }
        }
        .environment(\.layoutDirection, isRightToLeft ? .rightToLeft : .leftToRight)
        .accessibilityElement(children: .contain)
    }

    private var speciesRail: some View {
        GeometryReader { geometry in
            if #available(iOS 17.0, *) {
                ScrollView(.horizontal, showsIndicators: false) {
                    railItems(viewportWidth: geometry.size.width)
                }
                .contentMargins(.horizontal, HomeVisualTokens.contentHorizontalMargin, for: .scrollContent)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    railItems(viewportWidth: geometry.size.width)
                        .padding(.horizontal, HomeVisualTokens.contentHorizontalMargin)
                }
            }
        }
        .frame(height: railHeight + PPSpace.xs * 2)
    }

    /// Intrinsic-width destinations form one continuous rail. Selection changes
    /// the background and ink without changing chip width or scroll behavior.
    private func railItems(viewportWidth: CGFloat) -> some View {
        let labelWidth = max(44, viewportWidth - HomeVisualTokens.contentHorizontalMargin * 2 - 48)
        return HStack(spacing: PPSpace.sm) {
            categoryCell(
                nil,
                title: Language.get("All", alter: nil) ?? Language.get("all", alter: nil) ?? "All",
                isSelected: resolvedSelectedID == nil,
                maximumLabelWidth: labelWidth
            )
            .id("cat-strip-all")

            ForEach(categories) { category in
                categoryCell(
                    category,
                    title: category.title,
                    isSelected: HomeModelAdapter.mainKindID(category.raw) == resolvedSelectedID,
                    maximumLabelWidth: labelWidth
                )
                .id("cat-strip-\(category.id)")
            }
        }
        .padding(.vertical, PPSpace.xs)
        .animation(selectionAnimation, value: resolvedSelectedID)
    }

    private func categoryCell(
        _ category: HomeCategoryModel?,
        title: String,
        isSelected: Bool,
        maximumLabelWidth: CGFloat
    ) -> some View {
        let itemAccent = category.map { Color(uiColor: $0.accent) } ?? .ppPrimary
        return Button {
            // HomeStore owns the selection haptic and the existing delayed route.
            withAnimation(selectionAnimation) { onSelect(category) }
        } label: {
            HStack(spacing: PPSpace.xs) {
                Image(systemName: HomeCategoryModel.indicatorSymbol(for: category))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(isSelected ? Color.ppAccentText : Color.homeTextSecondary)
                    .opacity(isSelected ? 1 : 0.65)
                    .frame(width: 18, height: 18)
                    .accessibilityHidden(true)
                Text(title)
                    .font(HomeFont.medium(15))
                    .foregroundStyle(isSelected ? Color.ppTextPrimary : Color.ppTextSecondary)
                    .lineLimit(2)
                    .frame(maxWidth: maximumLabelWidth, alignment: .leading)
                    .fixedSize(horizontal: true, vertical: true)
            }
            .padding(.horizontal, PPSpace.md)
            .padding(.vertical, PPSpace.xs)
            .frame(minWidth: 64, minHeight: railHeight)
            .background {
                if isSelected {
                    selectionSurface(accent: itemAccent)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: HomeVisualTokens.compactCardCorner, style: .continuous))
        }
        .buttonStyle(HomeCardPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        .accessibilityIdentifier(category.map { "\(accessibilityPrefix).\($0.id)" } ?? "\(accessibilityPrefix).all")
    }

    @ViewBuilder
    private func selectionSurface(accent: Color) -> some View {
        let surface = RoundedRectangle(cornerRadius: HomeVisualTokens.compactCardCorner, style: .continuous)
            .fill(Color.ppTextPrimary.opacity(colorScheme == .dark ? 0.10 : 0.045))
            .overlay {
                RoundedRectangle(cornerRadius: HomeVisualTokens.compactCardCorner, style: .continuous)
                    .strokeBorder(
                        contrast == .increased ? Color.ppTextPrimary : Color.clear,
                        lineWidth: contrast == .increased ? 1.5 : 1
                    )
            }
        if motionIsDisabled {
            surface
        } else {
            surface.matchedGeometryEffect(id: "home.category.selection", in: focusNamespace)
        }
    }

    private func scrollToSelection(_ proxy: ScrollViewProxy, animated: Bool) {
        withAnimation(animated ? selectionAnimation : nil) {
            proxy.scrollTo(selectedScrollID, anchor: .center)
        }
    }
}

@available(iOS 15.0, *)
struct HomeCategoryRail: View {
    let categories: [HomeCategoryModel]
    let selectedID: Int?
    let entrancePresented: Bool
    let onSelect: (HomeCategoryModel?) -> Void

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
            isRightToLeft: layoutDirection == .rightToLeft,
            reduceMotion: reduceMotion,
            onSelect: onSelect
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
                    proxy.scrollTo(
                        selectedScrollID,
                        anchor: semanticLeadingAnchor(
                            viewportWidth: geometry.size.width
                        )
                    )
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

    private var selectedCategoryAccent: Color {
        guard let selectedID,
              let category = categories.first(where: {
                  HomeModelAdapter.mainKindID($0.raw) == selectedID
              }) else {
            return Color.ppPrimary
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

/// Continuous order journey driven only by the bridge-owned scalar progress.
/// NextGen V6 living motion with fluid spring retargeting, ambient beacon breathing halo,
/// traveling active shimmer tracer, and waypoint nodes.
private struct HomeOrderJourneyProgress: View {
    let progress: Double
    let accentColor: Color
    let trackColor: Color
    let beaconFillColor: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var colorScheme
    @State private var displayedProgress: Double
    @State private var isPulseActive = false
    @State private var shimmerPhase: CGFloat = 0.0

    private let routeHeight = PPSpace.xl + PPSpace.xs
    private let beaconDiameter = PPSpace.lg
    private let waypoints: [Double] = [0.0, 0.33, 0.66, 1.0]

    init(
        progress: Double,
        accentColor: Color,
        trackColor: Color,
        beaconFillColor: Color
    ) {
        self.progress = progress
        self.accentColor = accentColor
        self.trackColor = trackColor
        self.beaconFillColor = beaconFillColor
        _displayedProgress = State(
            initialValue: min(max(progress, 0), 1)
        )
    }

    var body: some View {
        GeometryReader { geometry in
            let totalWidth = max(geometry.size.width, 0)
            let halfBeacon = beaconDiameter / 2
            let availableWidth = max(totalWidth - beaconDiameter, 0)
            let currentProgress = bounded(displayedProgress)
            let travelDistance = availableWidth * currentProgress
            let beaconCenterX = halfBeacon + travelDistance

            ZStack {
                baseTrackLayer(
                    totalWidth: totalWidth,
                    halfBeacon: halfBeacon,
                    availableWidth: availableWidth
                )

                activeTrackLayer(
                    totalWidth: totalWidth,
                    halfBeacon: halfBeacon,
                    availableWidth: availableWidth,
                    beaconCenterX: beaconCenterX,
                    currentProgress: currentProgress
                )

                beaconNode(centerX: beaconCenterX)
            }
            .frame(width: totalWidth, height: routeHeight)
        }
        .frame(height: routeHeight)
        .accessibilityHidden(true)
        .onAppear {
            startLivingMotion()
        }
        .onChange(of: progress) { newProgress in
            retarget(to: newProgress)
        }
        .onChange(of: reduceMotion) { enabled in
            if enabled {
                displayedProgress = bounded(progress)
                isPulseActive = false
            } else {
                startLivingMotion()
            }
        }
    }

    private func baseTrackLayer(
        totalWidth: CGFloat,
        halfBeacon: CGFloat,
        availableWidth: CGFloat
    ) -> some View {
        ZStack {
            Capsule(style: .continuous)
                .fill(trackColor)
                .frame(height: trackHeight)
                .padding(.horizontal, halfBeacon)

            ForEach(waypoints, id: \.self) { fraction in
                let x = halfBeacon + (availableWidth * fraction)
                Circle()
                    .fill(trackColor)
                    .frame(width: endpointDiameter, height: endpointDiameter)
                    .position(x: x, y: routeHeight / 2)
            }
        }
        .frame(width: totalWidth, height: routeHeight)
    }

    @ViewBuilder
    private func activeTrackLayer(
        totalWidth: CGFloat,
        halfBeacon: CGFloat,
        availableWidth: CGFloat,
        beaconCenterX: CGFloat,
        currentProgress: Double
    ) -> some View {
        let startX = halfBeacon
        let activeWidth = max(beaconCenterX - startX, 0)

        ZStack {
            ForEach(waypoints, id: \.self) { fraction in
                if fraction <= currentProgress + 0.01 {
                    let x = halfBeacon + (availableWidth * fraction)
                    Circle()
                        .fill(accentColor)
                        .frame(width: endpointDiameter, height: endpointDiameter)
                        .position(x: x, y: routeHeight / 2)
                }
            }

            if activeWidth > 0 {
                ZStack {
                    Capsule(style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    accentColor.opacity(0.85),
                                    accentColor
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: activeWidth, height: trackHeight)

                    if !reduceMotion && activeWidth > 12 {
                        Capsule(style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color.clear,
                                        Color.white.opacity(colorScheme == .dark ? 0.45 : 0.65),
                                        Color.clear
                                    ],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: min(activeWidth * 0.40, 36), height: trackHeight)
                            .offset(x: (shimmerPhase * activeWidth) - (activeWidth / 2))
                            .clipShape(Capsule(style: .continuous))
                    }
                }
                .position(x: startX + (activeWidth / 2), y: routeHeight / 2)
            }
        }
        .frame(width: totalWidth, height: routeHeight)
    }

    private func beaconNode(centerX: CGFloat) -> some View {
        ZStack {
            if !reduceMotion {
                Circle()
                    .stroke(
                        accentColor.opacity(isPulseActive ? 0.0 : 0.40),
                        lineWidth: 2.0
                    )
                    .frame(
                        width: isPulseActive ? beaconDiameter * 1.52 : beaconDiameter * 0.96,
                        height: isPulseActive ? beaconDiameter * 1.52 : beaconDiameter * 0.96
                    )
                    .scaleEffect(isPulseActive ? 1.0 : 0.85)

                Circle()
                    .fill(accentColor.opacity(colorScheme == .dark ? 0.20 : 0.12))
                    .frame(width: beaconDiameter * 1.28, height: beaconDiameter * 1.28)
                    .blur(radius: 3.5)
            }

            Circle()
                .fill(beaconFillColor)
                .frame(width: beaconDiameter, height: beaconDiameter)
                .shadow(
                    color: accentColor.opacity(
                        contrast == .increased
                            ? 0
                            : (colorScheme == .dark ? 0.30 : 0.18)
                    ),
                    radius: 4,
                    y: 1.5
                )

            Circle()
                .stroke(
                    accentColor,
                    lineWidth: contrast == .increased ? 3.5 : 2.5
                )
                .frame(width: beaconDiameter, height: beaconDiameter)

            Circle()
                .fill(accentColor)
                .frame(
                    width: contrast == .increased
                        ? PPSpace.sm
                        : PPSpace.md / 2,
                    height: contrast == .increased
                        ? PPSpace.sm
                        : PPSpace.md / 2
                )
                .scaleEffect(isPulseActive ? 1.12 : 0.94)
        }
        .position(x: centerX, y: routeHeight / 2)
    }

    private func startLivingMotion() {
        let target = bounded(progress)
        if reduceMotion {
            displayedProgress = target
            return
        }

        withAnimation(
            .spring(
                response: 0.65,
                dampingFraction: 0.82,
                blendDuration: 0.10
            )
        ) {
            displayedProgress = target
        }

        withAnimation(
            .easeInOut(duration: 1.8)
                .repeatForever(autoreverses: true)
                .delay(0.2)
        ) {
            isPulseActive = true
        }

        withAnimation(
            .linear(duration: 2.4)
                .repeatForever(autoreverses: false)
                .delay(0.35)
        ) {
            shimmerPhase = 1.0
        }
    }

    private func retarget(to target: Double) {
        let resolvedTarget = bounded(target)
        if reduceMotion {
            displayedProgress = resolvedTarget
        } else {
            withAnimation(
                .spring(
                    response: 0.58,
                    dampingFraction: 0.82,
                    blendDuration: 0.10
                )
            ) {
                displayedProgress = resolvedTarget
            }
        }
    }

    private func bounded(_ value: Double) -> Double {
        min(max(value, 0), 1)
    }

    private var trackHeight: CGFloat {
        contrast == .increased ? PPSpace.md / 2 : PPSpace.xs
    }

    private var endpointDiameter: CGFloat {
        contrast == .increased ? PPSpace.sm + PPSpace.xxs : PPSpace.sm
    }
}

@available(iOS 15.0, *)
struct HomeOrderCard: View {
    let order: HomeOrderModel
    let onTap: () -> Void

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
                VStack(alignment: .leading, spacing: PPSpace.lg) {
                    if dynamicTypeSize.isAccessibilitySize {
                        accessibilityStatusHeader
                    } else {
                        compactStatusHeader
                    }

                    statusJourney
                    orderSummary
                }
                .padding(PPSpace.lg)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background {
                    cardShape.fill(Color.ppForeground)
                }
                .overlay {
                    cardShape.stroke(
                        statusAccent.opacity(colorScheme == .dark ? 0.30 : 0.18),
                        lineWidth: contrast == .increased ? 1.5 : 1
                    )
                }
                .clipShape(cardShape)
                .contentShape(cardShape)
                .shadow(
                    color: contrast == .increased
                        ? .clear
                        : Color.black.opacity(colorScheme == .dark ? 0.16 : 0.04),
                    radius: contrast == .increased ? 0 : 10,
                    y: contrast == .increased ? 0 : 4
                )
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
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var statusJourney: some View {
        if #available(iOS 17.0, *) {
            PPOrderLivingHandoffRail(
                statusKey: order.statusKey,
                statusTitle: order.statusTitle,
                statusHint: order.statusHint,
                fallbackStatusSymbol: statusSymbolName,
                accent: statusAccent,
                isRightToLeft: Language.isRTL(),
                presentation: .compact,
                showsFooter: false,
                titleForStep: { key, fallback in
                    Self.localizedStepTitle(for: key, fallback: fallback)
                }
            )
            .id(order.id)
        } else {
            HomeOrderJourneyProgress(
                progress: resolvedProgress,
                accentColor: statusAccent,
                trackColor: journeyTrackColor,
                beaconFillColor: statusStrongSurface
            )
            .id(order.id)
        }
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

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var productInformationHeight: CGFloat?
    @State private var productInformationRegions: [HomeProductInformationRegion: CGFloat] = [:]

    private var cardSizing = HomeUniversalCardSizing()

    init(section: HomeSectionModel, store: HomeStore, entrancePresented: Bool) {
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

    private var targetCardHeight: CGFloat {
        cardSizing.height(
            isAdvertisement: isAdsSection,
            isService: isServiceSection,
            measuredProductInformationHeight: productInformationHeight
        )
    }

    private var cardRailHeight: CGFloat {
        isAdsSection
            ? targetCardHeight
            : targetCardHeight + (PPSpace.xs * 2)
    }

    var body: some View {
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

            switch section.state {
            case .loading:
                GeometryReader { geometry in
                    HomeCardSkeletonRail(
                        cardWidth: cardWidth(
                            in: geometry.size.width
                        ),
                        cardHeight: targetCardHeight
                    )
                }
                .frame(height: cardRailHeight)
            case let .content(cards):
                GeometryReader { geometry in
                    let resolvedCardWidth = cardWidth(
                        in: geometry.size.width
                    )
                    ScrollView(.horizontal, showsIndicators: false) {
                        Group {
                            if isAdsSection {
                                LazyHStack(alignment: .top, spacing: HomeCarouselMetrics.gap) {
                                    railCards(cards, width: resolvedCardWidth)
                                }
                            } else {
                                // HomeModelAdapter caps these previews at 12
                                // items (8 for recommendations / buy-again).
                                // Measure that whole bounded set, including
                                // offscreen titles and metadata. A LazyHStack
                                // drops those preferences as cells leave view,
                                // resizing the cards and everything below them.
                                // Home's vertical feed remains lazy.
                                HStack(alignment: .top, spacing: HomeCarouselMetrics.gap) {
                                    railCards(cards, width: resolvedCardWidth)
                                }
                            }
                        }
                        .padding(.horizontal, HomeCarouselMetrics.inset)
                        .padding(.vertical, isAdsSection ? 0 : PPSpace.xs)
                    }
                    .contentMarginsCompat()
                    .environment(\.homeProductInformationHeight, productInformationHeight)
                    .environment(\.homeProductInformationRegions, productInformationRegions)
                    .onPreferenceChange(HomeProductInformationRegionsKey.self) { heights in
                        guard !isAdsSection else { return }
                        let resolved = heights.filter { $0.value.isFinite && $0.value >= 0 }
                            .mapValues { ceil($0) }
                        guard !resolved.isEmpty, resolved != productInformationRegions else { return }
                        var transaction = Transaction()
                        transaction.disablesAnimations = true
                        withTransaction(transaction) {
                            productInformationRegions = resolved
                        }
                    }
                    .onPreferenceChange(HomeProductInformationHeightPreferenceKey.self) { height in
                        guard !isAdsSection, height.isFinite, height > 0 else { return }
                        let resolvedHeight = ceil(height)
                        guard productInformationHeight != resolvedHeight else { return }
                        var transaction = Transaction()
                        transaction.disablesAnimations = true
                        withTransaction(transaction) {
                            productInformationHeight = resolvedHeight
                        }
                    }
                }
                .frame(height: cardRailHeight)
            case let .empty(title, message, actionTitle):
                HomeInlineState(
                    symbol: "tray",
                    title: title,
                    message: message,
                    actionTitle: actionTitle,
                    action: actionTitle == nil
                        ? nil
                        : { store.seeAll(section.kind) }
                )
                .padding(.horizontal, HomeCarouselMetrics.inset)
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
        ForEach(Array(cards.enumerated()), id: \.element.id) { ordinal, card in
            HomeUniversalCard(
                card: card,
                delegate: store.router.universalCardDelegate,
                onTap: { store.tapCard(card) },
                onQuantityChange: { store.setQuantity($0, for: card) },
                entrancePresented: entrancePresented,
                entranceOrdinal: ordinal
            )
            .frame(width: width)
        }
    }

    private func cardWidth(in viewportWidth: CGFloat) -> CGFloat {
        HomeCarouselMetrics.cardWidth(viewport: viewportWidth, accessibility: dynamicTypeSize.isAccessibilitySize)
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
        let isCompact = cardHeight < HomeVisualTokens.universalCardHeight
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
                    .overlay {
                        HomeSkeletonShimmer(phaseOffset: Double(index) * 0.18)
                            .clipShape(
                                RoundedRectangle(
                                    cornerRadius: HomeVisualTokens.universalCardCorner,
                                    style: .continuous
                                )
                            )
                    }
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

    var body: some View {
        AppRemoteImage(
            urlString: urlString,
            cacheKey: cacheKey,
            displaySize: displaySize,
            contentMode: swiftUIContentMode
        ) {
            placeholderView
        } failurePlaceholder: {
            placeholderView
        }
        .background(Color(uiColor: .ppSecondarySurface))
        .clipped()
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var placeholderView: some View {
        if let placeholder {
            Image(uiImage: placeholder)
                .resizable()
                .aspectRatio(contentMode: swiftUIContentMode)
        } else {
            Color(uiColor: .ppSecondarySurface)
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

/// Traveling shimmer overlay for skeleton placeholder cards.
/// A translucent gradient sweeps across the card surface to communicate
/// loading progress. Each card receives a phase offset so the wave
/// cascades across the rail rather than pulsing in unison.
private struct HomeSkeletonShimmer: View {
    let phaseOffset: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase: CGFloat = 0

    var body: some View {
        if reduceMotion {
            Color.clear
        } else {
            GeometryReader { geometry in
                let shimmerWidth = geometry.size.width * 0.45
                LinearGradient(
                    colors: [
                        Color.white.opacity(0),
                        Color.white.opacity(0.06),
                        Color.white.opacity(0.12),
                        Color.white.opacity(0.06),
                        Color.white.opacity(0),
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: shimmerWidth)
                .offset(x: -shimmerWidth + (phase * (geometry.size.width + shimmerWidth)))
                .onAppear {
                    withAnimation(
                        .linear(duration: 1.6)
                        .repeatForever(autoreverses: false)
                        .delay(phaseOffset)
                    ) {
                        phase = 1
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

// MARK: - Home horizontal cell appearance

/// Home owns initial section movement. A cell snapshots that ownership at
/// construction, so a later parent update cannot turn it into a second reveal.
/// High-frequency horizontal browsing uses alpha only, at unchanged bounds.
private struct HomeHorizontalCellReveal: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControlEnabled
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var revealed: Bool
    @State private var isStopped = false

    init(entranceAlreadyPlayed: Bool) {
        _revealed = State(initialValue: !entranceAlreadyPlayed)
    }

    func body(content: Content) -> some View {
        content
            .modifier(HomeCellOpacityPose(
                progress: revealed ? 1 : 0,
                isStatic: isStopped || reduceMotion || voiceOverEnabled
                    || switchControlEnabled || contrast == .increased
            ))
            .onAppear(perform: revealIfNeeded)
            .onChange(of: reduceMotion) { if $0 { settleImmediately() } }
            .onChange(of: voiceOverEnabled) { if $0 { settleImmediately() } }
            .onChange(of: switchControlEnabled) { if $0 { settleImmediately() } }
            .onChange(of: contrast) { if $0 == .increased { settleImmediately() } }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
                settleImmediately()
            }
            .onDisappear(perform: settleImmediately)
    }

    private func revealIfNeeded() {
        guard !revealed else { return }
        guard !reduceMotion, !voiceOverEnabled, !switchControlEnabled,
              contrast != .increased,
              UIApplication.shared.applicationState == .active else {
            settleImmediately()
            return
        }
        // The existing ForEach record identity retains this consumed phase
        // through category, quantity and image updates. No queue or delay.
        withAnimation(.easeOut(duration: 0.16)) { revealed = true }
    }

    private func settleImmediately() {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            isStopped = true
            revealed = true
        }
    }
}

private struct HomeCellOpacityPose: AnimatableModifier {
    var progress: Double
    let isStatic: Bool

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let amount = isStatic ? 1 : min(max(progress, 0), 1)
        content.opacity(0.94 + 0.06 * amount)
    }
}

extension View {
    /// Keep caller ordering inputs; scrolling never gets an ordinal delay.
    func homeHorizontalCellReveal(
        ordinal _: Int,
        entranceAlreadyPlayed: Bool
    ) -> some View {
        modifier(HomeHorizontalCellReveal(
            entranceAlreadyPlayed: entranceAlreadyPlayed
        ))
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
    let motionAlreadyPlayed: Bool
    let onMotionSettled: () -> Void
    let action: () -> Void

    var body: some View {
        PureLensCardV2(
            motionReady: motionReady,
            motionAlreadyPlayed: motionAlreadyPlayed,
            onMotionSettled: onMotionSettled,
            action: action
        )
        .tint(HomePureLensColors.signal)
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
    let motionAlreadyPlayed: Bool
    let onMotionSettled: () -> Void
    let action: () -> Void

    var body: some View {
        let title = Language.get("pure_lens_account_title", alter: nil) ?? ""
        let purpose = Language.get("home_pure_lens_subtitle", alter: nil) ?? ""
        let openCamera = Language.get("home_pure_lens_action", alter: nil) ?? ""
        let spokenAction = Language.get("home_pure_lens_a11y", alter: nil) ?? ""

        Button {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            action()
        } label: {
            HomeLensCardLabel(
                title: title,
                purpose: purpose,
                openCamera: openCamera,
                motionReady: motionReady
            )
        }
        .buttonStyle(HomeLensPressStyle())
        .onAppear { acknowledgeReadiness(motionReady) }
        .onChange(of: motionReady, perform: acknowledgeReadiness)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spokenAction))
        .accessibilityHint(Text(verbatim: purpose))
        .accessibilityAddTraits(.isButton)
        .accessibilityInputLabels([openCamera, title, spokenAction])
        .accessibilityIdentifier("home.pureLens.open")
    }

    private func acknowledgeReadiness(_ ready: Bool) {
        if ready && !motionAlreadyPlayed {
            onMotionSettled()
        }
    }
}

@available(iOS 16.0, *)
private struct HomeLensCardLabel: View {
    let title: String
    let purpose: String
    let openCamera: String
    let motionReady: Bool

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.horizontalSizeClass) private var widthClass
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityShowButtonShapes) private var showButtonShapes
    @Environment(\.homePureLensIsPressed) private var isPressed
    @ScaledMetric(relativeTo: .body) private var minimumCopyWidth: CGFloat = 146

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: HomeVisualTokens.cardCorner, style: .continuous)
        Group {
            if typeSize.isAccessibilitySize {
                copy
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: PPSpace.base) {
                        copy.frame(minWidth: minimumCopyWidth, idealWidth: minimumCopyWidth,
                                   maxWidth: .infinity, alignment: .leading)
                        HomeLensRangefinder(
                            diameter: widthClass == .regular ? 144 : 112,
                            motionReady: motionReady
                        )
                    }
                    VStack(alignment: .leading, spacing: PPSpace.xs) {
                        HStack(spacing: PPSpace.md) {
                            heading.frame(maxWidth: .infinity, alignment: .leading)
                            HomeLensRangefinder(diameter: 56, motionReady: motionReady)
                        }
                        explanation
                        cameraCommand
                    }
                }
            }
        }
        .multilineTextAlignment(.leading)
        .padding(.horizontal, widthClass == .regular ? PPSpace.xxl : PPSpace.lg)
        .padding(.vertical, PPSpace.base)
        .frame(maxWidth: .infinity, minHeight: HomeVisualTokens.minimumTouchTarget, alignment: .leading)
        .background(Color.ppSurfaceElevated, in: shape)
        .overlay {
            shape.strokeBorder(
                isPressed ? Color.ppTextPrimary : HomeVisualTokens.cardBorder(colorScheme: scheme, contrast: contrast),
                lineWidth: isPressed ? 2 : HomeVisualTokens.cardBorderWidth(contrast: contrast)
            )
            .allowsHitTesting(false)
        }
        .contentShape(shape)
    }

    private var copy: some View {
        VStack(alignment: .leading, spacing: PPSpace.xs) {
            heading
            explanation
            cameraCommand
        }
    }

    private var heading: some View {
        Text(verbatim: title)
            .font(HomeFont.title1())
            .foregroundStyle(Color.ppTextPrimary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var explanation: some View {
        Text(verbatim: purpose)
            .font(HomeFont.callout())
            .foregroundStyle(contrast == .increased ? Color.ppTextPrimary : Color.ppTextSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var cameraCommand: some View {
        Label {
            Text(verbatim: openCamera)
                .font(HomeFont.headline())
                .underline(showButtonShapes)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "camera")
                .font(.body.weight(.semibold))
        }
        .labelStyle(.titleAndIcon)
        .foregroundStyle(isPressed || contrast == .increased ? Color.ppTextPrimary : Color.ppAccentText)
        .padding(.top, PPSpace.sm)
    }
}

/// A printed rangefinder focus scale surrounds a coaxial multi-coated 7-blade optical lens.
/// Both the aperture diaphragm and sight marks respond synchronously to press focus-lock.
@available(iOS 16.0, *)
private struct HomeLensRangefinder: View {
    let diameter: CGFloat
    let motionReady: Bool

    @Environment(\.homePureLensIsPressed) private var isPressed
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        ZStack {
            Circle().fill(Color.ppWarmPorcelain)

            HomeLensAliveLens(
                isPressed: isPressed,
                motionReady: motionReady
            )
            .padding(diameter * 0.085)

            Circle()
                .strokeBorder(Color.ppTextSecondary.opacity(contrast == .increased ? 0.7 : 0.24),
                              lineWidth: 1)

            Canvas { context, size in
                let radius = min(size.width, size.height) / 2
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                for index in -4...4 {
                    let angle = CGFloat(index) * .pi / 16 - .pi / 2
                    let length = radius * (index.isMultiple(of: 2) ? 0.095 : 0.055)
                    let outer = radius - 2
                    let inner = outer - length
                    var tick = Path()
                    tick.move(to: CGPoint(x: center.x + cos(angle) * inner,
                                          y: center.y + sin(angle) * inner))
                    tick.addLine(to: CGPoint(x: center.x + cos(angle) * outer,
                                             y: center.y + sin(angle) * outer))
                    context.stroke(tick, with: .color(index == 0 ? Color.ppPrimary : Color.ppTextSecondary),
                                   lineWidth: index == 0 ? 2 : 1)
                }
            }

            let marks = HomeLensFocusMarks()
            ZStack {
                marks.stroke(Color.black.opacity(0.44), lineWidth: 2.6)
                marks.stroke(.white, lineWidth: 1.35)
            }
            .frame(width: diameter * 0.58, height: diameter * 0.115)
            .scaleEffect(x: isPressed && !reduceMotion ? 0.88 : 1, y: 1)
            .animation(
                reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.88),
                value: isPressed
            )
            .offset(y: -diameter * 0.16)
        }
        .frame(width: diameter, height: diameter)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

@available(iOS 16.0, *)
private struct HomeLensAliveLens: View {
    let isPressed: Bool
    let motionReady: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.scenePhase) private var scenePhase

    @State private var isVisible = false
    @State private var isAppActive = UIApplication.shared.applicationState == .active
    @State private var accumulatedBreathTime: TimeInterval = 0
    @State private var activeWindowStart: Date?
    @State private var focusLockProgress: CGFloat = 0

    private var isForegroundActive: Bool {
        isAppActive || scenePhase == .active
    }

    private var isAmbientPaused: Bool {
        !(motionReady && isVisible && isForegroundActive && !reduceMotion && !isPressed)
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: isAmbientPaused)) { timeline in
            let breathTime: TimeInterval = {
                guard !reduceMotion else { return 0 }
                let liveDelta: TimeInterval
                if !isAmbientPaused, let start = activeWindowStart {
                    liveDelta = max(0, timeline.date.timeIntervalSince(start))
                } else {
                    liveDelta = 0
                }
                return accumulatedBreathTime + liveDelta
            }()

            HomeLensOpticalCanvas(
                breathTime: breathTime,
                focusLockProgress: focusLockProgress,
                reduceMotion: reduceMotion,
                reduceTransparency: reduceTransparency,
                colorScheme: colorScheme,
                contrast: contrast
            )
            .onChange(of: timeline.date) { date in
                if !isAmbientPaused && activeWindowStart == nil {
                    activeWindowStart = date
                }
            }
        }
        .onAppear {
            isVisible = true
            isAppActive = UIApplication.shared.applicationState == .active
            focusLockProgress = isPressed ? 1 : 0
            syncAmbientClock()
        }
        .onDisappear {
            isVisible = false
            syncAmbientClock()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            isAppActive = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            isAppActive = false
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
            isAppActive = false
        }
        .onChange(of: scenePhase) { newPhase in
            if newPhase == .active {
                isAppActive = true
            } else {
                isAppActive = UIApplication.shared.applicationState == .active
            }
        }
        .onChange(of: isAmbientPaused) { _ in
            syncAmbientClock()
        }
        .onChange(of: isPressed) { pressed in
            let target: CGFloat = pressed ? 1 : 0
            if reduceMotion {
                focusLockProgress = target
            } else {
                withAnimation(.spring(response: 0.22, dampingFraction: 0.88)) {
                    focusLockProgress = target
                }
            }
        }
    }

    private func syncAmbientClock(now: Date = Date()) {
        if isAmbientPaused {
            if let start = activeWindowStart {
                accumulatedBreathTime += max(0, now.timeIntervalSince(start))
                activeWindowStart = nil
            }
        } else if activeWindowStart == nil {
            activeWindowStart = now
        }
    }
}

@available(iOS 16.0, *)
private struct HomeLensOpticalCanvas: View, Animatable {
    let breathTime: TimeInterval
    var focusLockProgress: CGFloat
    let reduceMotion: Bool
    let reduceTransparency: Bool
    let colorScheme: ColorScheme
    let contrast: ColorSchemeContrast

    var animatableData: CGFloat {
        get { focusLockProgress }
        set { focusLockProgress = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            let radius = side / 2
            guard radius > 4 else { return }

            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let clampedLock = max(0, min(1, focusLockProgress))
            let primaryBreath = sin(breathTime * (2 * .pi / 3.2))
            let microHunt = 0.28 * sin(breathTime * (2 * .pi / 1.45) + 0.65)
            let organicWave = reduceMotion ? 0 : (primaryBreath + microHunt) / 1.28
            let breathAttenuated = organicWave * Double(1 - clampedLock)
            let orbitAngle: CGFloat = reduceMotion ? 0 : CGFloat(breathTime * (2 * .pi / 6.4)) * (1 - clampedLock)
            let pulseWave = reduceMotion ? 0.5 : (0.5 + 0.5 * sin(breathTime * (2 * .pi / 2.2)))

            let isDark = colorScheme == .dark
            let isHighContrast = contrast == .increased
            let showFineVernier = side >= 72

            // 1. Stepped satin platinum-titanium barrel (light mode) / gunmetal-titanium (dark mode)
            let barrelRect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
            let barrelPath = Path(ellipseIn: barrelRect)
            context.fill(
                barrelPath,
                with: .radialGradient(
                    Gradient(colors: [
                        isDark ? Color(red: 0.34, green: 0.34, blue: 0.39) : Color(red: 0.87, green: 0.86, blue: 0.88),
                        isDark ? Color(red: 0.21, green: 0.21, blue: 0.26) : Color(red: 0.67, green: 0.66, blue: 0.71)
                    ]),
                    center: CGPoint(x: center.x - radius * 0.24, y: center.y - radius * 0.24),
                    startRadius: radius * 0.12,
                    endRadius: radius
                )
            )
            context.stroke(
                barrelPath,
                with: .color(
                    isDark
                        ? Color.white.opacity(isHighContrast ? 0.68 : 0.34)
                        : Color.ppTextSecondary.opacity(isHighContrast ? 0.68 : 0.32)
                ),
                lineWidth: isHighContrast ? 1.5 : 1.0
            )

            // 2. Coupled optical collar ticks & top Pure Pets crimson index
            let collarOuter = radius * 0.94
            let collarInner = radius * (showFineVernier ? 0.87 : 0.85)
            let collarRotation = CGFloat(breathAttenuated) * (.pi / 22) - CGFloat(clampedLock) * (.pi / 13)
            let tickCount = showFineVernier ? 24 : 12
            for index in 0..<tickCount {
                let angle = CGFloat(index) * (2 * .pi / CGFloat(tickCount)) - .pi / 2 + collarRotation
                let isCardinal = index.isMultiple(of: showFineVernier ? 6 : 3)
                let innerR = isCardinal ? collarInner - radius * 0.015 : collarInner
                var tick = Path()
                tick.move(to: CGPoint(x: center.x + cos(angle) * innerR, y: center.y + sin(angle) * innerR))
                tick.addLine(to: CGPoint(x: center.x + cos(angle) * collarOuter, y: center.y + sin(angle) * collarOuter))
                let defaultTickColor: Color = isDark
                    ? Color.white.opacity(isCardinal ? (isHighContrast ? 0.72 : 0.44) : (isHighContrast ? 0.42 : 0.22))
                    : Color.ppTextPrimary.opacity(isCardinal ? (isHighContrast ? 0.82 : 0.56) : (isHighContrast ? 0.52 : 0.28))
                let tickColor: Color = index == 0 ? Color.ppPrimary : defaultTickColor
                context.stroke(tick, with: .color(tickColor), lineWidth: index == 0 ? 1.8 : (isCardinal ? 1.1 : 0.75))
            }

            // Inner chamfer shoulder ring
            let shoulderR = radius * 0.82
            let shoulderRect = CGRect(x: center.x - shoulderR, y: center.y - shoulderR, width: shoulderR * 2, height: shoulderR * 2)
            context.stroke(
                Path(ellipseIn: shoulderRect),
                with: .color(
                    isDark
                        ? Color.white.opacity(isHighContrast ? 0.32 : 0.16)
                        : Color.white.opacity(isHighContrast ? 0.78 : 0.62)
                ),
                lineWidth: 0.9
            )

            // 3. Curved deep optical sapphire glass pupil & T* anti-reflective substrate
            let boreR = radius * 0.76
            let boreRect = CGRect(x: center.x - boreR, y: center.y - boreR, width: boreR * 2, height: boreR * 2)
            let borePath = Path(ellipseIn: boreRect)
            context.fill(
                borePath,
                with: .radialGradient(
                    Gradient(colors: [
                        isDark ? Color(red: 0.12, green: 0.16, blue: 0.26) : Color(red: 0.22, green: 0.30, blue: 0.46),
                        isDark ? Color(red: 0.06, green: 0.08, blue: 0.14) : Color(red: 0.13, green: 0.18, blue: 0.30)
                    ]),
                    center: CGPoint(x: center.x - boreR * 0.14, y: center.y - boreR * 0.14),
                    startRadius: boreR * 0.04,
                    endRadius: boreR
                )
            )

            context.drawLayer { boreContext in
                boreContext.clip(to: borePath)

                // Deep sapphire & crimson thin-film optical well tint gliding subtly across glass curvature
                if !reduceTransparency {
                    let coatAngle = orbitAngle - .pi * 0.75
                    let coatCenter = CGPoint(
                        x: center.x + cos(coatAngle) * boreR * 0.22,
                        y: center.y + sin(coatAngle) * boreR * 0.22
                    )
                    boreContext.fill(
                        borePath,
                        with: .radialGradient(
                            Gradient(colors: [
                                Color.ppInfo.opacity(isDark ? 0.34 : 0.46),
                                Color.ppPrimary.opacity(isDark ? 0.18 : 0.24),
                                Color.clear
                            ]),
                            center: coatCenter,
                            startRadius: boreR * 0.05,
                            endRadius: boreR * 0.98
                        )
                    )
                }

                // 4. Seven overlapping beveled iris blades framing the live heptagonal aperture
                let bladeCount = 7
                let baseOpenRatio = 0.36 + 0.095 * CGFloat(breathAttenuated)
                let lockedOpenRatio = 0.21
                let openRatio = baseOpenRatio * (1 - clampedLock) + lockedOpenRatio * clampedLock
                let apertureR = boreR * openRatio
                let halfSectorCos: Double = cos(Double.pi / Double(bladeCount))
                let vertexR = apertureR / CGFloat(halfSectorCos)
                let apertureSpin = CGFloat(breathAttenuated) * 0.26 + clampedLock * 0.34
                let stepAngle = 2 * .pi / CGFloat(bladeCount)

                for i in 0..<bladeCount {
                    let a0 = apertureSpin + CGFloat(i) * stepAngle
                    let a1 = apertureSpin + CGFloat(i + 1) * stepAngle
                    let p0 = CGPoint(x: center.x + cos(a0) * vertexR, y: center.y + sin(a0) * vertexR)
                    let p1 = CGPoint(x: center.x + cos(a1) * vertexR, y: center.y + sin(a1) * vertexR)

                    let dx = p1.x - p0.x
                    let dy = p1.y - p0.y
                    let edgeLength = max(0.001, hypot(dx, dy))
                    let ux = dx / edgeLength
                    let uy = dy / edgeLength
                    let outerExtend = boreR * 1.18
                    let tailPoint = CGPoint(x: p0.x + ux * outerExtend, y: p0.y + uy * outerExtend)
                    let rootPoint = CGPoint(x: p0.x - ux * (boreR * 0.22), y: p0.y - uy * (boreR * 0.22))
                    let outwardNormal = CGPoint(
                        x: cos(a0 + stepAngle * 0.5) * boreR * 1.15,
                        y: sin(a0 + stepAngle * 0.5) * boreR * 1.15
                    )
                    let outerCap = CGPoint(x: center.x + outwardNormal.x, y: center.y + outwardNormal.y)

                    var blade = Path()
                    blade.move(to: p0)
                    blade.addLine(to: tailPoint)
                    blade.addLine(to: outerCap)
                    blade.addLine(to: rootPoint)
                    blade.closeSubpath()

                    let shadeDelta = Double(i % 2) * 0.032
                    let bladeStart = isDark
                        ? Color(red: 0.28 + shadeDelta, green: 0.30 + shadeDelta, blue: 0.36 + shadeDelta)
                        : Color(red: 0.56 + shadeDelta, green: 0.59 + shadeDelta, blue: 0.67 + shadeDelta)
                    let bladeEnd = isDark
                        ? Color(red: 0.18 + shadeDelta * 0.5, green: 0.20 + shadeDelta * 0.5, blue: 0.25 + shadeDelta * 0.5)
                        : Color(red: 0.36 + shadeDelta * 0.5, green: 0.40 + shadeDelta * 0.5, blue: 0.49 + shadeDelta * 0.5)
                    boreContext.fill(
                        blade,
                        with: .linearGradient(
                            Gradient(colors: [bladeStart, bladeEnd]),
                            startPoint: p0,
                            endPoint: outerCap
                        )
                    )

                    // Overlapping blade bevel highlight
                    var bevel = Path()
                    bevel.move(to: p0)
                    bevel.addLine(to: tailPoint)
                    boreContext.stroke(
                        bevel,
                        with: .color(
                            Color.white.opacity(
                                isDark
                                    ? (isHighContrast ? 0.56 : 0.28)
                                    : (isHighContrast ? 0.72 : 0.48)
                            )
                        ),
                        lineWidth: isHighContrast ? 1.15 : 0.8
                    )
                }

                // 5. Living recognition core inside the open pupil (shifts toward PureLens emerald on focus lock)
                let corePulseScale = 1.0 + 0.11 * CGFloat(pulseWave) * (1 - clampedLock)
                let coreRingR = apertureR * 0.58 * corePulseScale
                let coreRect = CGRect(
                    x: center.x - coreRingR,
                    y: center.y - coreRingR,
                    width: coreRingR * 2,
                    height: coreRingR * 2
                )
                let beaconOpacity = reduceTransparency
                    ? (clampedLock > 0.35 ? 0.92 : 0.62)
                    : (0.38 + 0.34 * pulseWave * Double(1 - clampedLock) + Double(clampedLock) * 0.52)
                let beaconColor: Color = clampedLock > 0.35 ? Color.ppSuccess : Color.ppInfo
                boreContext.stroke(
                    Path(ellipseIn: coreRect),
                    with: .color(beaconColor.opacity(beaconOpacity)),
                    lineWidth: isHighContrast ? 1.5 : 1.15
                )

                if !reduceMotion {
                    var opticalSweep = Path()
                    opticalSweep.addArc(
                        center: center,
                        radius: coreRingR * 1.24,
                        startAngle: Angle(radians: Double(orbitAngle) - 0.55),
                        endAngle: Angle(radians: Double(orbitAngle) + 0.68),
                        clockwise: false
                    )
                    boreContext.stroke(
                        opticalSweep,
                        with: .color(beaconColor.opacity(0.42 + 0.45 * Double(clampedLock))),
                        style: StrokeStyle(lineWidth: max(1.1, boreR * 0.04), lineCap: .round)
                    )
                }

                let centerDotR = max(1.6, boreR * (0.044 + 0.016 * CGFloat(pulseWave) * (1 - clampedLock) + 0.025 * clampedLock))
                boreContext.fill(
                    Path(ellipseIn: CGRect(
                        x: center.x - centerDotR,
                        y: center.y - centerDotR,
                        width: centerDotR * 2,
                        height: centerDotR * 2
                    )),
                    with: .color((clampedLock > 0.35 ? Color.ppSuccess : Color.ppPrimary).opacity(0.70 + 0.25 * pulseWave * Double(1 - clampedLock) + 0.30 * Double(clampedLock)))
                )

                // 6. Curved T* multi-coating glass meniscus catchlight
                let glintAngle = CGFloat(breathAttenuated) * 0.26 - .pi * 0.72 + sin(orbitAngle) * 0.14
                let arcR = boreR * 0.80
                var topMeniscus = Path()
                topMeniscus.addArc(
                    center: center,
                    radius: arcR,
                    startAngle: Angle(radians: Double(glintAngle - 0.55)),
                    endAngle: Angle(radians: Double(glintAngle + 0.42)),
                    clockwise: false
                )
                if reduceTransparency {
                    boreContext.stroke(
                        topMeniscus,
                        with: .color(Color.ppInfo),
                        style: StrokeStyle(lineWidth: max(1.5, boreR * 0.075), lineCap: .round)
                    )
                } else {
                    boreContext.stroke(
                        topMeniscus,
                        with: .linearGradient(
                            Gradient(colors: [
                                Color.white.opacity(isDark ? 0.68 : 0.86),
                                Color.ppInfo.opacity(isDark ? 0.45 : 0.55),
                                Color.clear
                            ]),
                            startPoint: CGPoint(x: center.x - boreR * 0.65, y: center.y - boreR * 0.65),
                            endPoint: CGPoint(x: center.x + boreR * 0.35, y: center.y - boreR * 0.15)
                        ),
                        style: StrokeStyle(lineWidth: max(2.0, boreR * 0.11), lineCap: .round)
                    )
                }

                // Subtle crimson counter-glint on opposite glass curvature
                var counterArc = Path()
                counterArc.addArc(
                    center: center,
                    radius: boreR * 0.66,
                    startAngle: Angle(radians: Double(glintAngle + .pi - 0.38)),
                    endAngle: Angle(radians: Double(glintAngle + .pi + 0.38)),
                    clockwise: false
                )
                boreContext.stroke(
                    counterArc,
                    with: .color(Color.ppPrimary.opacity(reduceTransparency ? 0.75 : (isDark ? 0.40 : 0.48))),
                    style: StrokeStyle(lineWidth: max(1.2, boreR * 0.055), lineCap: .round)
                )
            }

            // Crisp bore inner lip ring
            context.stroke(
                borePath,
                with: .color(isDark ? Color.black.opacity(0.55) : Color.ppTextPrimary.opacity(0.28)),
                lineWidth: 1.15
            )
        }
    }
}

private struct HomeLensFocusMarks: Shape {
    func path(in rect: CGRect) -> Path {
        let tip = rect.height * 0.42
        var path = Path()
        for (edge, direction) in [(rect.minX, CGFloat(1)), (rect.maxX, CGFloat(-1))] {
            path.move(to: CGPoint(x: edge + direction * tip, y: rect.minY))
            path.addLine(to: CGPoint(x: edge, y: rect.minY))
            path.addLine(to: CGPoint(x: edge, y: rect.maxY))
            path.addLine(to: CGPoint(x: edge + direction * tip, y: rect.maxY))
        }
        return path
    }
}

private struct HomeLensPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .environment(\.homePureLensIsPressed, configuration.isPressed)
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
