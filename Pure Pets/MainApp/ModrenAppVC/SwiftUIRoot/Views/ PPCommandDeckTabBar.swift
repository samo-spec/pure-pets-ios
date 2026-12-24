//
//  PPCommandDeckTabBar.swift
//  Pure Pets
//
//  Pure Pets — Morphic Command Dock
//  Four persistent destinations + one independent Create command.
//
//  Deployment: iOS 17+
//
//  Design contract
//  ---------------
//  • One full-width dock plane spans the screen edge-to-edge.
//  • The host owns the material surface, hairline and physical safe-area fill.
//  • A rounded selection plate follows the active destination.
//  • The center Create medallion is a single SwiftUI-owned action.
//  • The five actions retain stable order and UIKit route ownership.
//  • UIKit measures the complete dock and safe-area clearance once.
//

import Foundation
import SwiftUI

// MARK: - Tab Model

@available(iOS 17.0, *)
public enum PPCommandDeckTab: String, CaseIterable, Identifiable, Hashable, Sendable {
    case home
    case myAds
    case chats
    case menu

    public var id: Self { self }

    /// Reuses the existing root-route copy rather than introducing a second
    /// vocabulary for the same UIKit destinations.
    public var title: String {
        switch self {
        case .home:
            Language.get("MainPage", alter: "MainPage") ?? "MainPage"
        case .myAds:
            Language.get("menu_action_orders", alter: "menu_action_orders") ?? "menu_action_orders"
        case .chats:
            Language.get("root_tab_inbox", alter: "Inbox") ?? "Inbox"
        case .menu:
            Language.get("user_menu_tab_title", alter: "user_menu_tab_title") ?? "user_menu_tab_title"
        }
    }

    /// The visual title remains concise; VoiceOver receives the richer
    /// localized destination name where the product provides one.
    public var accessibilityLabel: String {
        switch self {
        case .chats:
            Language.get("a11y_tab_inbox", alter: title) ?? title
        default:
            title
        }
    }

    public var accessibilityHint: String {
        switch self {
        case .chats:
            Language.get(
                "a11y_tab_inbox_hint",
                alter: "View notifications, reminders and chats"
            ) ?? "View notifications, reminders and chats"
        default:
            ""
        }
    }

    /// Non-directional symbols only: each one mirrors safely between Arabic
    /// RTL and English LTR, and each has a filled counterpart so the selected
    /// state is legible without relying on color alone.
    public var systemImage: String {
        switch self {
        case .home:
            "house"
        case .myAds:
            "bag"
        case .chats:
            "tray.full"
        case .menu:
            "person.crop.circle"
        }
    }

    public var selectedSystemImage: String {
        switch self {
        case .home:
            "house.fill"
        case .myAds:
            "bag.fill"
        case .chats:
            "tray.full.fill"
        case .menu:
            "person.crop.circle.fill"
        }
    }

    fileprivate var accessibilityIdentifier: String {
        "pp.commandDeck.\(rawValue)"
    }
}

// MARK: - Theme

@available(iOS 17.0, *)
public struct PPCommandDeckTheme {
    /// Source-bound Pure Pets roles. The deck uses the product surface and ink
    /// system rather than inheriting an arbitrary AccentColor.
    public var accent: Color
    public var createTint: Color
    public var surface: Color
    public var selectedSurface: Color
    public var inactiveInk: Color
    public var border: Color

    public init(
        accent: Color = .ppAccentText,
        createTint: Color = .ppPrimary,
        surface: Color = .ppSurfaceElevated,
        selectedSurface: Color = .ppAccentText,
        inactiveInk: Color = .ppTextSecondary,
        border: Color = .ppSurfaceBorder
    ) {
        self.accent = accent
        self.createTint = createTint
        self.surface = surface
        self.selectedSurface = selectedSurface
        self.inactiveInk = inactiveInk
        self.border = border
    }

    public static let `default` = PPCommandDeckTheme()
}

// MARK: - Localized Copy

@available(iOS 17.0, *)
public struct PPCommandDeckCopy {
    public var navigationLabel: LocalizedStringKey
    public var createLabel: LocalizedStringKey
    public var createHint: LocalizedStringKey

    public init(
        navigationLabel: LocalizedStringKey = "a11y_command_deck_navigation",
        createLabel: LocalizedStringKey = "Add",
        createHint: LocalizedStringKey = "a11y_root_create_hint"
    ) {
        self.navigationLabel = navigationLabel
        self.createLabel = createLabel
        self.createHint = createHint
    }

    public static let `default` = PPCommandDeckCopy()
}

// MARK: - Metrics

@available(iOS 17.0, *)
private enum PPCommandDeckMetrics {
    /// The dock row plus its accepted top and bottom breathing insets.
    /// The physical home-indicator safe area is added exactly once by the host.
    static let deckHeight: CGFloat = 64
    static let accessibilityDeckHeight: CGFloat = 120
    static let deckHorizontalPadding: CGFloat = 12
    static let maximumRowWidth: CGFloat = 600
    static let fullWidthTopInset: CGFloat = 8
    /// Preserve the previously accepted 16pt bottom breathing space.
    static let bottomBreathingInset: CGFloat = 16
    static let minimumBottomContentClearance: CGFloat =
        deckHeight + fullWidthTopInset + bottomBreathingInset
    static let iconPointSize: CGFloat = 21
    static let labelPointSize: CGFloat = 11
    static let accessibilityLabelPointSize: CGFloat = 10
    static let labelSpacing: CGFloat = 2
    static let minimumTouchWidth: CGFloat = 44
    static let selectionPlateCornerRadius: CGFloat = 15
    static let activeRailWidth: CGFloat = 20
    static let activeRailHeight: CGFloat = 2
    static let createButtonSize: CGFloat = 38
    static let createButtonCornerRadius: CGFloat = 13
    static let planeTopCornerRadius: CGFloat = PPCorner.card
}

/// One motion vocabulary for the dock: quick selection continuity, restrained
/// press feedback, and a short-distance entrance with a Reduce Motion fallback.
@available(iOS 17.0, *)
enum PPCommandDeckMotion {
    static let selectionSpring: Animation =
        .spring(response: 0.30, dampingFraction: 0.88, blendDuration: 0.02)
    static let pressFeedback: Animation = .easeOut(duration: 0.12)
    static let unreadCount: Animation = .snappy(duration: 0.18)

}

// MARK: - Public Command Deck

/// Pure Pets Morphic Command Dock:
/// - Home / Order History / Inbox / Profile are persistent destinations.
/// - Create is one independent central command and never becomes selected.
/// - The host draws a full-width material plane and owns the safe-area fill.
/// - SwiftUI owns presentation/RTL; UIKit retains route and state transitions.
@available(iOS 17.0, *)
public struct PPCommandDeckTabBar: View {

    /// The visual plane is edge-to-edge; only row content is horizontally padded.
    public static let hostHorizontalInset: CGFloat = 0
    public static let hostTopInset: CGFloat =
        PPCommandDeckMetrics.fullWidthTopInset
    public static let hostBottomInset: CGFloat =
        PPCommandDeckMetrics.bottomBreathingInset
    public static let hostMaximumWidth: CGFloat =
        PPCommandDeckMetrics.maximumRowWidth
    public static let minimumBottomContentClearance: CGFloat =
        PPCommandDeckMetrics.minimumBottomContentClearance
    public static let accessibilityExpandedDeckHeight: CGFloat =
        PPCommandDeckMetrics.accessibilityDeckHeight

    /// Keep the five-action horizontal navigation topology at every size;
    /// only its vertical label treatment expands for accessibility categories.
    public static func usesExpandedLayout(for size: DynamicTypeSize) -> Bool {
        size >= .xxxLarge
    }

    @Binding private var selection: PPCommandDeckTab

    private let unreadChats: Int
    private let sessionState: PPRootSessionState
    private let theme: PPCommandDeckTheme
    private let copy: PPCommandDeckCopy
    private let onCreate: () -> Void

    @Environment(\.dynamicTypeSize)
    private var dynamicTypeSize

    @Namespace
    private var selectionNamespace

    public init(
        selection: Binding<PPCommandDeckTab>,
        unreadChats: Int = 0,
        sessionState: PPRootSessionState = .init(),
        theme: PPCommandDeckTheme = .default,
        copy: PPCommandDeckCopy = .default,
        onCreate: @escaping () -> Void
    ) {
        self._selection = selection
        self.unreadChats = max(0, unreadChats)
        self.sessionState = sessionState
        self.theme = theme
        self.copy = copy
        self.onCreate = onCreate
    }

    public var body: some View {
        deckSurface
            .disabled(sessionState.isAnyBlocked)
            .accessibilityHidden(sessionState.isAnyBlocked)
    }

    private var usesExpandedAccessibilityLayout: Bool {
        Self.usesExpandedLayout(for: dynamicTypeSize)
    }

    private var activeDeckHeight: CGFloat {
        usesExpandedAccessibilityLayout
            ? PPCommandDeckMetrics.accessibilityDeckHeight
            : PPCommandDeckMetrics.deckHeight
    }

    private var deckContent: some View {
        HStack(alignment: .center, spacing: 4) {
            destinationTile(.home)
            destinationTile(.myAds)

            createButton
                .frame(maxWidth: .infinity)

            destinationTile(.chats)
            destinationTile(.menu)
        }
        .padding(.horizontal, PPCommandDeckMetrics.deckHorizontalPadding)
        .frame(maxWidth: PPCommandDeckMetrics.maximumRowWidth)
        .frame(maxWidth: .infinity)
        .frame(minHeight: activeDeckHeight)
        .contentShape(Rectangle())
    }

    private func destinationTile(_ tab: PPCommandDeckTab) -> some View {
        PPCommandDeckTile(
            tab: tab,
            isSelected: selection == tab,
            unreadChats: unreadChats,
            sessionState: sessionState,
            theme: theme,
            selectionNamespace: selectionNamespace,
            onTap: { handleTap(on: tab) }
        )
    }

    private var deckSurface: some View {
        deckContent
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(copy.navigationLabel)
            .accessibilityIdentifier("pp.commandDeck.fullWidth")
    }

    // MARK: Create command

    private var createButton: some View {
        Button {
            // The root store owns the single haptic and presentation decision.
            onCreate()
        } label: {
            createLabel
                .foregroundStyle(Color.ppTextPrimary)
                .frame(minWidth: PPCommandDeckMetrics.minimumTouchWidth, maxWidth: .infinity)
                .frame(minHeight: activeDeckHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(PPCommandDeckPressStyle(pressedScale: 0.96))
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(copy.createLabel)
        .accessibilityHint(copy.createHint)
        .accessibilityIdentifier("pp.commandDeck.create")
        .accessibilityShowsLargeContentViewer {
            Label(copy.createLabel, systemImage: "plus")
        }
    }

    @ViewBuilder
    private var createLabel: some View {
        if usesExpandedAccessibilityLayout {
            VStack(spacing: PPCommandDeckMetrics.labelSpacing) {
                createIcon
                Text(Language.get("Add", alter: "Add") ?? "Add")
                    .font(.custom(
                        "Beiruti-Medium",
                        size: PPCommandDeckMetrics.accessibilityLabelPointSize,
                        relativeTo: .caption2
                    ))
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                    .frame(maxWidth: .infinity)
            }
            .frame(maxWidth: .infinity)
        } else {
            ViewThatFits(in: .horizontal) {
                VStack(spacing: PPCommandDeckMetrics.labelSpacing) {
                    createIcon
                    Text(Language.get("Add", alter: "Add") ?? "Add")
                        .font(.custom(
                            "Beiruti-Medium",
                            size: PPCommandDeckMetrics.labelPointSize,
                            relativeTo: .caption2
                        ))
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                }
                .frame(maxWidth: .infinity)

                createIcon
            }
        }
    }

    private var createIcon: some View {
        let buttonShape = RoundedRectangle(
            cornerRadius: PPCommandDeckMetrics.createButtonCornerRadius,
            style: .continuous
        )
        let innerRingShape = RoundedRectangle(
            cornerRadius: max(0, PPCommandDeckMetrics.createButtonCornerRadius - 1),
            style: .continuous
        )
        return Image(systemName: "plus")
            .font(.system(size: dynamicTypeSize.isAccessibilitySize ? 21 : 18, weight: .semibold))
            .foregroundStyle(Color.white)
            .frame(width: PPCommandDeckMetrics.createButtonSize, height: PPCommandDeckMetrics.createButtonSize)
            .background(buttonShape.fill(theme.createTint))
            .overlay {
                innerRingShape
                    .strokeBorder(Color.white.opacity(0.28), lineWidth: 1)
                    .padding(1)
                    .allowsHitTesting(false)
            }
    }

    // MARK: Interaction

    private func handleTap(on tab: PPCommandDeckTab) {
        // The root binding intentionally receives reselection so the existing
        // coordinator can pop the active navigation stack.
        guard selection != tab else {
            selection = tab
            return
        }

        // Route immediately; only the local selection indicator animates.
        selection = tab
    }
}

// MARK: - Destination Tile

@available(iOS 17.0, *)
private struct PPCommandDeckTile: View {

    let tab: PPCommandDeckTab
    let isSelected: Bool
    let unreadChats: Int
    let sessionState: PPRootSessionState
    let theme: PPCommandDeckTheme
    let selectionNamespace: Namespace.ID
    let onTap: () -> Void

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.colorSchemeContrast)
    private var contrast

    @Environment(\.dynamicTypeSize)
    private var dynamicTypeSize

    @Environment(\.accessibilityReduceMotion)
    private var reduceMotion

    private var usesExpandedAccessibilityLayout: Bool {
        PPCommandDeckTabBar.usesExpandedLayout(for: dynamicTypeSize)
    }

    private var tileHeight: CGFloat {
        usesExpandedAccessibilityLayout
            ? PPCommandDeckMetrics.accessibilityDeckHeight
            : PPCommandDeckMetrics.deckHeight
    }

    var body: some View {
        Button(action: onTap) {
            labelContent
                .frame(minWidth: PPCommandDeckMetrics.minimumTouchWidth, maxWidth: .infinity)
                .frame(minHeight: tileHeight)
                .background {
                    if isSelected {
                        selectionPlate
                            .animation(
                                reduceMotion ? nil : PPCommandDeckMotion.selectionSpring,
                                value: isSelected
                            )
                    }
                }
                .contentShape(
                    RoundedRectangle(
                        cornerRadius: PPCommandDeckMetrics.selectionPlateCornerRadius,
                        style: .continuous
                    )
                )
        }
        .buttonStyle(PPCommandDeckPressStyle(pressedScale: 0.96))
        .frame(maxWidth: .infinity)
        .accessibilityLabel(tab.accessibilityLabel)
        .accessibilityHint(Text(tab.accessibilityHint))
        .accessibilityValue(accessibilityValue)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(tab.accessibilityIdentifier)
        .accessibilityShowsLargeContentViewer {
            Label(tab.title, systemImage: tab.selectedSystemImage)
        }
    }

    @ViewBuilder
    private var selectionPlate: some View {
        if reduceMotion {
            selectionPlateAppearance
        } else {
            selectionPlateAppearance
                .matchedGeometryEffect(
                    id: "pp.commandDeck.activePlate",
                    in: selectionNamespace
                )
        }
    }

    private var selectionPlateBaseOpacity: Double {
        colorScheme == .dark ? 0.23 : 0.10
    }

    private var selectionPlateFill: LinearGradient {
        let base = selectionPlateBaseOpacity
        return LinearGradient(
            stops: [
                .init(color: theme.selectedSurface.opacity(base), location: 0.0),
                .init(color: theme.selectedSurface.opacity(base), location: 0.30),
                .init(color: theme.selectedSurface.opacity(base * 0.36), location: 0.65),
                .init(color: theme.selectedSurface.opacity(0.0), location: 1.0)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    private var activeRailFill: Color {
        contrast == .increased ? Color.ppTextPrimary : theme.accent
    }

    private var activeRailHeight: CGFloat {
        contrast == .increased ? 3 : PPCommandDeckMetrics.activeRailHeight
    }

    private var selectionPlateAppearance: some View {
        RoundedRectangle(
            cornerRadius: PPCommandDeckMetrics.selectionPlateCornerRadius,
            style: .continuous
        )
        .fill(selectionPlateFill)
        .overlay(alignment: .top) {
            Capsule()
                .fill(activeRailFill)
                .frame(
                    width: PPCommandDeckMetrics.activeRailWidth,
                    height: activeRailHeight
                )
                .padding(.top, 2)
                .accessibilityHidden(true)
        }
        .overlay {
            if contrast == .increased {
                RoundedRectangle(
                    cornerRadius: PPCommandDeckMetrics.selectionPlateCornerRadius,
                    style: .continuous
                )
                .strokeBorder(theme.accent, lineWidth: 1.5)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Accessibility categories retain the same five destinations and order,
    /// but trade horizontal density for a taller, two-line label rail. The
    /// label font scales with Dynamic Type instead of disappearing at AX sizes.
    @ViewBuilder
    private var labelContent: some View {
        if usesExpandedAccessibilityLayout {
            VStack(spacing: PPCommandDeckMetrics.labelSpacing) {
                icon
                Text(tab.title)
                    .font(.custom(
                        isSelected ? "Beiruti-Bold" : "Beiruti-Medium",
                        size: PPCommandDeckMetrics.accessibilityLabelPointSize,
                        relativeTo: .caption2
                    ))
                    .lineLimit(2)
                    .minimumScaleFactor(0.72)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
            }
            .frame(maxWidth: .infinity)
            .foregroundStyle(ink)
        } else {
            ViewThatFits(in: .horizontal) {
                fullLabel
                icon
            }
            .foregroundStyle(ink)
        }
    }

    private var fullLabel: some View {
        VStack(spacing: PPCommandDeckMetrics.labelSpacing) {
            icon
            Text(tab.title)
                .font(.custom(
                    isSelected ? "Beiruti-Bold" : "Beiruti-Medium",
                    size: PPCommandDeckMetrics.labelPointSize,
                    relativeTo: .caption2
                ))
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var iconBase: some View {
        if tab == .menu {
            // The shared view switches between the guest menu symbol and the signed-in avatar.
            PPRootAvatarView(sessionState: sessionState, isSelected: isSelected)
                .frame(width: 32, height: 32)
                .accessibilityHidden(true)
        } else {
            let image = Image(
                systemName: isSelected
                    ? tab.selectedSystemImage
                    : tab.systemImage
            )
            image
                .font(
                    .system(
                        size: dynamicTypeSize.isAccessibilitySize ? 24 : PPCommandDeckMetrics.iconPointSize,
                        weight: isSelected ? .semibold : .regular
                    )
                )
                .foregroundStyle(isSelected ? theme.accent : ink)
                .contentTransition(
                    reduceMotion ? .opacity : .symbolEffect(.replace)
                )
                .animation(
                    reduceMotion ? nil : PPCommandDeckMotion.selectionSpring,
                    value: isSelected
                )
        }
    }

    private var icon: some View {
        iconBase
            .frame(width: 36, height: 32)
            .overlay(alignment: .topTrailing) {
                if tab == .chats, unreadChats > 0 {
                    PPCommandDeckUnreadBadge(
                        count: unreadChats,
                        tint: .ppTextPrimary
                    )
                    .alignmentGuide(.top) { $0[.top] + 4 }
                    .alignmentGuide(.trailing) { $0[.trailing] - 5 }
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .scale(scale: 0.6).combined(with: .opacity)
                    )
                    .accessibilityHidden(true)
                }
            }
            .animation(
                reduceMotion ? nil : PPCommandDeckMotion.unreadCount,
                value: unreadChats
            )
    }

    private var ink: Color {
        if isSelected {
            // The active plate and icon carry the accent; text keeps the
            // stronger semantic foreground for consistent contrast.
            return Color.ppTextPrimary
        }
        if contrast == .increased {
            return colorScheme == .dark ? Color.white : Color.ppTextPrimary
        }
        return theme.inactiveInk
    }

    private var accessibilityValue: Text {
        let selectedTitle = Language.get("a11y_command_deck_selected", alter: "selected") ?? "selected"
        if tab == .chats, unreadChats > 0 {
            let unreadFormat = Language.get(
                "a11y_command_deck_unread_count",
                alter: "%d unread chats"
            ) ?? "%d unread chats"
            let unread = Text(verbatim: String.localizedStringWithFormat(
                unreadFormat,
                unreadChats
            ))

            if isSelected {
                return Text(verbatim: selectedTitle)
                    + Text(verbatim: ", ")
                    + unread
            }

            return unread
        }

        if isSelected {
            return Text(verbatim: selectedTitle)
        }

        return Text(verbatim: "")
    }
}

// MARK: - Unread Badge

@available(iOS 17.0, *)
private struct PPCommandDeckUnreadBadge: View {

    let count: Int
    let tint: Color

    @Environment(\.locale)
    private var locale

    @Environment(\.accessibilityReduceMotion)
    private var reduceMotion

    var body: some View {
        Text(displayText)
            .font(
                .system(
                    size: 9,
                    weight: .bold,
                    design: .rounded
                )
            )
            .monospacedDigit()
            .contentTransition(reduceMotion ? .identity : .numericText())
            .foregroundStyle(Color.ppSurfaceElevated)
            .padding(.horizontal, 4)
            .frame(minWidth: 16, minHeight: 16)
            .background(tint, in: Capsule())
            .overlay {
                Capsule().strokeBorder(Color.white.opacity(0.55), lineWidth: 1)
            }
    }

    private var displayText: String {
        let cappedCount = min(max(0, count), 99)
        let number = cappedCount.formatted(.number.locale(locale))

        return count > 99 ? "\(number)+" : number
    }
}

// MARK: - Press Feedback

@available(iOS 17.0, *)
private struct PPCommandDeckPressStyle: ButtonStyle {

    var pressedScale: CGFloat = 0.96

    @Environment(\.accessibilityReduceMotion)
    private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(
                configuration.isPressed && !reduceMotion ? pressedScale : 1
            )
            .opacity(configuration.isPressed ? 0.94 : 1)
            .animation(
                reduceMotion ? nil : PPCommandDeckMotion.pressFeedback,
                value: configuration.isPressed
            )
    }
}

// MARK: - Plane Surface & Top Transition Seam (LUMA A + E + Top Corner Arch)

/// Single owner of the Command Deck's full-width continuous top-cornered plane
/// (`PPCorner.card` = `22pt`) and `A + E` top transition seam (bounded pre-umbra
/// contact halo + unlocked `.regularMaterial` refraction + `1pt` concentric
/// dichromatic glass chamfer feathered cleanly into the side bezels).
///
/// Kept purely decorative (`allowsHitTesting(false)`, `accessibilityHidden(true)`)
/// inside `.background` and `.overlay` so measured dock height (`88pt + safeAreaBottom`)
/// and UIKit touch passthrough remain unchanged.
@available(iOS 17.0, *)
private struct PPCommandDeckPlaneSurfaceModifier: ViewModifier {

    private static let topCornerRadius: CGFloat =
        PPCommandDeckMetrics.planeTopCornerRadius
    private static let preUmbraHeight: CGFloat = 5
    private static let chamferHalfStep: CGFloat = 0.5
    private static let highContrastRuleWidth: CGFloat = 1
    private static let topArchMaskHeight: CGFloat = topCornerRadius + 6

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.accessibilityReduceTransparency)
    private var reduceTransparency

    @Environment(\.colorSchemeContrast)
    private var contrast

    private var dockShape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: Self.topCornerRadius,
            bottomLeadingRadius: 0,
            bottomTrailingRadius: 0,
            topTrailingRadius: Self.topCornerRadius,
            style: .continuous
        )
    }

    private var usesOpaquePlane: Bool {
        reduceTransparency || contrast == .increased
    }

    private var materialTintOpacity: Double {
        colorScheme == .dark ? 0.76 : 0.79
    }

    func body(content: Content) -> some View {
        content
            .background {
                dockPlaneFill
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .overlay(alignment: .top) {
                if !usesOpaquePlane {
                    curvedPreUmbraHalo
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .overlay {
                topArchChamfer
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
    }

    @ViewBuilder
    private var dockPlaneFill: some View {
        if usesOpaquePlane {
            dockShape
                .fill(Color.ppSurfaceElevated)
        } else {
            dockShape
                .fill(.regularMaterial)
                .overlay {
                    dockShape
                        .fill(Color.ppSurfaceElevated.opacity(materialTintOpacity))
                }
        }
    }

    /// Pure even-odd vector crescent (`0` offscreen compositing groups or blur shadows)
    /// projecting the `5pt` pre-umbra strictly outside the `22pt` continuous top arch.
    private var curvedPreUmbraHalo: some View {
        let bandHeight = Self.topCornerRadius + Self.preUmbraHeight + 4
        return PPCommandDeckPreUmbraCrescentShape(
            topCornerRadius: Self.topCornerRadius,
            preUmbraHeight: Self.preUmbraHeight
        )
        .fill(
            LinearGradient(
                stops: colorScheme == .dark
                    ? [
                        .init(color: .clear, location: 0.0),
                        .init(color: Color.black.opacity(0.08), location: 0.14),
                        .init(color: Color.black.opacity(0.24), location: 0.24),
                        .init(color: .clear, location: 0.92)
                    ]
                    : [
                        .init(color: .clear, location: 0.0),
                        .init(color: Color.black.opacity(0.015), location: 0.14),
                        .init(color: Color.black.opacity(0.048), location: 0.24),
                        .init(color: .clear, location: 0.92)
                    ],
                startPoint: .top,
                endPoint: .bottom
            ),
            style: FillStyle(eoFill: true)
        )
        .frame(maxWidth: .infinity)
        .frame(height: bandHeight)
        .offset(y: -Self.preUmbraHeight)
    }

    @ViewBuilder
    private var topArchChamfer: some View {
        Group {
            if contrast == .increased {
                ZStack {
                    dockShape
                        .strokeBorder(
                            Color.ppSurfaceBorder,
                            lineWidth: Self.highContrastRuleWidth
                        )
                    dockShape
                        .strokeBorder(
                            Color.ppTextPrimary.opacity(
                                colorScheme == .dark ? 0.44 : 0.36
                            ),
                            lineWidth: Self.highContrastRuleWidth
                        )
                }
            } else if reduceTransparency {
                curvedDichromaticStroke(
                    outerLightOpacity: 0.08,
                    outerBorderOpacity: 1.0,
                    outerDarkOpacity: 0.42,
                    specularLightOpacity: 0.55,
                    specularDarkOpacity: 0.06
                )
            } else {
                curvedDichromaticStroke(
                    outerLightOpacity: 0.085,
                    outerBorderOpacity: 0.32,
                    outerDarkOpacity: 0.46,
                    specularLightOpacity: 0.74,
                    specularDarkOpacity: 0.075
                )
            }
        }
        .mask(alignment: .top) {
            LinearGradient(
                stops: [
                    .init(color: .white, location: 0.0),
                    .init(color: .white, location: 0.72),
                    .init(color: .clear, location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: Self.topArchMaskHeight)
        }
    }

    private func curvedDichromaticStroke(
        outerLightOpacity: Double,
        outerBorderOpacity: Double,
        outerDarkOpacity: Double,
        specularLightOpacity: Double,
        specularDarkOpacity: Double
    ) -> some View {
        ZStack {
            if colorScheme == .dark {
                dockShape
                    .strokeBorder(
                        Color.black.opacity(outerDarkOpacity),
                        lineWidth: Self.chamferHalfStep
                    )
            } else {
                dockShape
                    .strokeBorder(
                        Color.ppSurfaceBorder.opacity(outerBorderOpacity),
                        lineWidth: Self.chamferHalfStep
                    )
                dockShape
                    .strokeBorder(
                        Color.black.opacity(outerLightOpacity),
                        lineWidth: Self.chamferHalfStep
                    )
            }

            dockShape
                .inset(by: Self.chamferHalfStep)
                .strokeBorder(
                    Color.white.opacity(
                        colorScheme == .dark
                            ? specularDarkOpacity
                            : specularLightOpacity
                    ),
                    lineWidth: Self.chamferHalfStep
                )
        }
    }
}

@available(iOS 17.0, *)
private struct PPCommandDeckPreUmbraCrescentShape: Shape {

    var topCornerRadius: CGFloat
    var preUmbraHeight: CGFloat

    func path(in rect: CGRect) -> Path {
        let arch = UnevenRoundedRectangle(
            topLeadingRadius: topCornerRadius,
            bottomLeadingRadius: 0,
            bottomTrailingRadius: 0,
            topTrailingRadius: topCornerRadius,
            style: .continuous
        )
        var path = Path()
        path.addPath(arch.path(in: rect))
        let innerHeight = max(0, rect.height - preUmbraHeight)
        path.addPath(
            arch.path(
                in: CGRect(
                    x: rect.minX,
                    y: rect.minY + preUmbraHeight,
                    width: rect.width,
                    height: innerHeight
                )
            )
        )
        return path
    }
}

@available(iOS 17.0, *)
extension View {
    func ppCommandDeckPlaneSurface() -> some View {
        modifier(PPCommandDeckPlaneSurfaceModifier())
    }
}

// MARK: - Previews

#if DEBUG
@available(iOS 17.0, *)
private struct PPCommandDeckPreviewHost: View {

    @State private var selection: PPCommandDeckTab = .home

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.ppBackground.ignoresSafeArea()

            VStack(spacing: 0) {
                PPCommandDeckTabBar(
                    selection: $selection,
                    unreadChats: 4,
                    onCreate: {}
                )
                .padding(.top, PPCommandDeckTabBar.hostTopInset)
                .padding(.bottom, PPCommandDeckTabBar.hostBottomInset)
                .frame(maxWidth: PPCommandDeckTabBar.hostMaximumWidth)
                .frame(maxWidth: .infinity, alignment: .center)

                Color.clear.frame(height: 34)
            }
            .frame(maxWidth: .infinity)
            .ppCommandDeckPlaneSurface()
        }
    }
}

@available(iOS 17.0, *)
#Preview("Command Deck — Arabic RTL") {
    PPCommandDeckPreviewHost()
        .environment(\.layoutDirection, .rightToLeft)
}

@available(iOS 17.0, *)
#Preview("Command Deck — English LTR") {
    PPCommandDeckPreviewHost()
        .environment(\.layoutDirection, .leftToRight)
}

@available(iOS 17.0, *)
#Preview("Command Deck — Dark") {
    PPCommandDeckPreviewHost()
        .environment(\.layoutDirection, .rightToLeft)
        .preferredColorScheme(.dark)
}

@available(iOS 17.0, *)
#Preview("Command Deck — Reduce Transparency") {
    PPCommandDeckPreviewHost()
        .environment(\.layoutDirection, .rightToLeft)
}

@available(iOS 17.0, *)
#Preview("Command Deck — AX5 Arabic RTL") {
    PPCommandDeckPreviewHost()
        .environment(\.layoutDirection, .rightToLeft)
        .environment(\.dynamicTypeSize, .accessibility5)
}

@available(iOS 17.0, *)
#Preview("Command Deck — AX5 English LTR") {
    PPCommandDeckPreviewHost()
        .environment(\.layoutDirection, .leftToRight)
        .environment(\.dynamicTypeSize, .accessibility5)
}
#endif
