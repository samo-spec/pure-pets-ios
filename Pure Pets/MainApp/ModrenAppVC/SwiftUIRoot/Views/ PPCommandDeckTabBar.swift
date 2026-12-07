//
//  PPCommandDeckTabBar.swift
//  Pure Pets
//
//  Pure Pets — Signal Rail Navigation
//  Four persistent destinations + one independent Create command.
//
//  Deployment: iOS 17+
//
//  Design contract
//  ---------------
//  • A rounded, shadowed surface floats inside the screen edges.
//  • The physical bottom safe area remains a separate, empty spacer.
//  • A single matched-geometry signal rail follows the active destination.
//  • The center Create medallion is distinct but never becomes selected.
//  • The floating surface is centered and capped on iPad.
//  • UIKit measures the complete floating dock and safe-area clearance once.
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
            Language.get("chatsTitle", alter: "chatsTitle") ?? "chatsTitle"
        case .menu:
            Language.get("user_menu_tab_title", alter: "user_menu_tab_title") ?? "user_menu_tab_title"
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
            "message"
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
            "message.fill"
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
        selectedSurface: Color = .ppSoftRose,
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
        createLabel: LocalizedStringKey = "a11y_tab_add",
        createHint: LocalizedStringKey = "a11y_btn_add_new_hint"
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
    /// Base row height; the floating host margins and physical safe-area
    /// spacer are added once by the overlay's measured-clearance contract.
    static let deckHeight: CGFloat = 64
    static let accessibilityDeckHeight: CGFloat = 120
    static let deckHorizontalPadding: CGFloat = 8
    static let maximumRowWidth: CGFloat = 600
    static let floatingHorizontalInset: CGFloat = 16
    static let floatingTopInset: CGFloat = 8
    /// Additional separation beneath the floating dock, above the untouched
    /// system home-indicator safe area. This lifts the surface by 8pt.
    static let floatingBottomBreathingInset: CGFloat = 16
    static let floatingCornerRadius: CGFloat = 23
    static let floatingShadowRadius: CGFloat = 18
    static let floatingShadowYOffset: CGFloat = 8
    static let minimumBottomContentClearance: CGFloat =
        deckHeight + floatingTopInset + floatingBottomBreathingInset
    static let iconPointSize: CGFloat = 21
    static let labelPointSize: CGFloat = 11
    static let accessibilityLabelPointSize: CGFloat = 10
    static let labelSpacing: CGFloat = 2
    static let minimumTouchWidth: CGFloat = 44
    static let activeRailWidth: CGFloat = 30
    static let activeRailHeight: CGFloat = 3
    static let createButtonSize: CGFloat = 38
}

/// One motion vocabulary for the dock: quick selection continuity, restrained
/// press feedback, and a short-distance entrance with a Reduce Motion fallback.
@available(iOS 17.0, *)
enum PPCommandDeckMotion {
    static let selectionSpring: Animation =
        .spring(response: 0.18, dampingFraction: 0.98, blendDuration: 0.02)
    static let pressFeedback: Animation = .easeOut(duration: 0.12)
    static let unreadCount: Animation = .snappy(duration: 0.18)

    static func dockTransition(reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .opacity : .offset(y: 10).combined(with: .opacity)
    }
}

// MARK: - Public Command Deck

/// Pure Pets Signal Rail:
/// - Home / My Ads / Chats / Menu are persistent destinations.
/// - Create is an independent central command and never becomes selected.
/// - The floating surface stays detached from screen edges and above the
///   host-owned, empty home-indicator spacer.
/// - SwiftUI owns RTL mirroring and the UIKit host owns route/state transitions.
@available(iOS 17.0, *)
public struct PPCommandDeckTabBar: View {

    /// Host-owned margins keep the rounded deck detached from screen edges.
    public static let hostHorizontalInset: CGFloat =
        PPCommandDeckMetrics.floatingHorizontalInset
    public static let hostTopInset: CGFloat =
        PPCommandDeckMetrics.floatingTopInset
    public static let hostBottomInset: CGFloat =
        PPCommandDeckMetrics.floatingBottomBreathingInset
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

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.colorSchemeContrast)
    private var contrast

    @Environment(\.accessibilityReduceMotion)
    private var reduceMotion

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
        HStack(alignment: .center, spacing: 0) {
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
        .animation(
            reduceMotion ? nil : PPCommandDeckMotion.selectionSpring,
            value: selection
        )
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
            .background {
                RoundedRectangle(
                    cornerRadius: PPCommandDeckMetrics.floatingCornerRadius,
                    style: .continuous
                )
                .fill(theme.surface)
                .overlay {
                    RoundedRectangle(
                        cornerRadius: PPCommandDeckMetrics.floatingCornerRadius,
                        style: .continuous
                    )
                    .strokeBorder(
                        deckBorderColor.opacity(contrast == .increased ? 1 : 0.72),
                        lineWidth: contrast == .increased ? 1.5 : 0.8
                    )
                    .allowsHitTesting(false)
                }
            }
            .shadow(
                color: Color.black.opacity(colorScheme == .dark ? 0.32 : 0.13),
                radius: PPCommandDeckMetrics.floatingShadowRadius,
                x: 0,
                y: PPCommandDeckMetrics.floatingShadowYOffset
            )
            .accessibilityElement(children: .contain)
            .accessibilityLabel(copy.navigationLabel)
            .accessibilityIdentifier("pp.commandDeck.floating")
    }

    private var deckBorderColor: Color {
        contrast == .increased ? Color.ppTextPrimary : theme.border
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
        Image(systemName: "plus")
            .font(.system(size: dynamicTypeSize.isAccessibilitySize ? 21 : 18, weight: .semibold))
            .foregroundStyle(Color.white)
            .frame(width: PPCommandDeckMetrics.createButtonSize, height: PPCommandDeckMetrics.createButtonSize)
            .background(Circle().fill(theme.createTint))
            .overlay {
                Circle()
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
                .overlay(alignment: .top) {
                    if isSelected {
                        Capsule()
                            .fill(contrast == .increased ? Color.ppTextPrimary : theme.accent)
                            .frame(width: PPCommandDeckMetrics.activeRailWidth,
                                   height: PPCommandDeckMetrics.activeRailHeight)
                            .matchedGeometryEffect(
                                id: "pp.commandDeck.activeRail",
                                in: selectionNamespace
                            )
                            .transition(.opacity)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(PPCommandDeckPressStyle(pressedScale: 1))
        .frame(maxWidth: .infinity)
        .accessibilityLabel(tab.title)
        .accessibilityValue(accessibilityValue)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(tab.accessibilityIdentifier)
        .accessibilityShowsLargeContentViewer {
            Label(tab.title, systemImage: tab.selectedSystemImage)
        }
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
            // The profile destination carries the signed-in user's identity;
            // guests retain the existing animated guest-profile treatment.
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
                .contentTransition(
                    reduceMotion ? .opacity : .symbolEffect(.replace)
                )
        }
    }

    private var icon: some View {
        iconBase
            .frame(width: 36, height: 32)
            .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(theme.selectedSurface)
                    .opacity(isSelected ? 1 : 0)
                    .allowsHitTesting(false)
            }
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
            // The active rail and icon tile carry the accent; text keeps the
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

// MARK: - Previews

#if DEBUG
@available(iOS 17.0, *)
private struct PPCommandDeckPreviewHost: View {

    @State private var selection: PPCommandDeckTab = .home

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.ppBackground.ignoresSafeArea()

            PPCommandDeckTabBar(
                selection: $selection,
                unreadChats: 4,
                onCreate: {}
            )
            .padding(.horizontal, PPCommandDeckTabBar.hostHorizontalInset)
            .padding(.top, PPCommandDeckTabBar.hostTopInset)
            .padding(.bottom, PPCommandDeckTabBar.hostBottomInset)
            .frame(maxWidth: PPCommandDeckTabBar.hostMaximumWidth)
            .frame(maxWidth: .infinity, alignment: .center)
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
        .environment(\.accessibilityReduceTransparency, true)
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
