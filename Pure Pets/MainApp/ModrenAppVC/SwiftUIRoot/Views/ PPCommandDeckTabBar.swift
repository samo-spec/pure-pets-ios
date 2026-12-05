//
//  PPCommandDeckTabBar.swift
//  Pure Pets
//
//  PurePets Navigation OS — Pinned Dock
//  Four destinations + one Create command on one quiet navigation surface.
//
//  Deployment: iOS 17+
//
//  Design contract
//  ---------------
//  • A single opaque surface meets the screen edge and home-indicator area.
//  • A brand seam and filled symbol mark the current destination, not Create.
//  • The center command is distinct without creating a floating second surface.
//  • UIKit measures the occupied height; no external dock margins.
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
            "square.grid.2x2"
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
            "square.grid.2x2.fill"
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
        createTint: Color = .ppTextPrimary,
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
    /// Deck height drives the hosted content clearance, so it is the single
    /// source of vertical truth for the whole bottom system.
    static let deckHeight: CGFloat = 64
    static let deckHorizontalPadding: CGFloat = 6
    static let tileCornerRadius: CGFloat = PPCorner.small
    static let maximumRowWidth: CGFloat = 600
    static let iconPointSize: CGFloat = 22
    static let labelPointSize: CGFloat = 12
    static let labelSpacing: CGFloat = 3
    static let minimumTouchWidth: CGFloat = 44
    static let activeRailWidth: CGFloat = 28
    static let activeRailHeight: CGFloat = 3
    static var tileHeight: CGFloat { deckHeight }
}

// MARK: - Public Command Deck

/// PurePets bottom navigation:
/// - Home / Orders / Chats / Menu are destinations.
/// - Create is an independent command and never becomes selected.
/// - SwiftUI owns RTL mirroring; this component never reverses content manually.
/// - The opaque surface remains legible with Reduce Transparency enabled.
@available(iOS 17.0, *)
public struct PPCommandDeckTabBar: View {

    /// The deck owns its breathing space inside the measured overlay.
    public static let hostHorizontalInset: CGFloat = 0
    public static let hostTopInset: CGFloat = 0
    public static let hostBottomInset: CGFloat = 0
    public static let minimumBottomContentClearance: CGFloat =
        PPCommandDeckMetrics.deckHeight + 14

    @Binding private var selection: PPCommandDeckTab

    private let unreadChats: Int
    private let sessionState: PPRootSessionState
    private let theme: PPCommandDeckTheme
    private let copy: PPCommandDeckCopy
    private let onCreate: () -> Void

    @Environment(\.dynamicTypeSize)
    private var dynamicTypeSize

    @Environment(\.colorSchemeContrast)
    private var contrast

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.displayScale)
    private var displayScale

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

    private var deckContent: some View {
        HStack(alignment: .center, spacing: 0) {
            PPCommandDeckTile(
                tab: .home,
                isSelected: selection == .home,
                unreadChats: unreadChats,
                theme: theme,
                onTap: { handleTap(on: .home) }
            )

            PPCommandDeckTile(
                tab: .myAds,
                isSelected: selection == .myAds,
                unreadChats: unreadChats,
                theme: theme,
                onTap: { handleTap(on: .myAds) }
            )

            createButton
                .frame(maxWidth: .infinity)

            PPCommandDeckTile(
                tab: .chats,
                isSelected: selection == .chats,
                unreadChats: unreadChats,
                theme: theme,
                onTap: { handleTap(on: .chats) }
            )

            PPCommandDeckTile(
                tab: .menu,
                isSelected: selection == .menu,
                unreadChats: unreadChats,
                theme: theme,
                onTap: { handleTap(on: .menu) }
            )
        }
        .padding(.horizontal, PPCommandDeckMetrics.deckHorizontalPadding)
        .frame(maxWidth: PPCommandDeckMetrics.maximumRowWidth)
        .frame(maxWidth: .infinity)
        .frame(height: PPCommandDeckMetrics.deckHeight)
        .contentShape(Rectangle())
    }

    private var deckSurface: some View {
        deckContent
            .background(theme.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(deckBorderColor, lineWidth: contrast == .increased ? 1.5 : 1)
                    .allowsHitTesting(false)
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 14)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(copy.navigationLabel)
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
                .foregroundStyle(inactiveInk)
                .frame(minWidth: PPCommandDeckMetrics.minimumTouchWidth, maxWidth: .infinity)
                .frame(height: PPCommandDeckMetrics.tileHeight)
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
        if dynamicTypeSize < .xxxLarge {
            ViewThatFits(in: .horizontal) {
                VStack(spacing: PPCommandDeckMetrics.labelSpacing) {
                    createIcon
                    Text(Language.get("Add", alter: "Add") ?? "Add")
                        .font(PPFont.medium(PPCommandDeckMetrics.labelPointSize))
                        .lineLimit(1)
                }
                .fixedSize(horizontal: true, vertical: false)

                createIcon
            }
        } else {
            createIcon
        }
    }

    private var createIcon: some View {
        Image(systemName: "plus")
            .font(.system(size: dynamicTypeSize.isAccessibilitySize ? 22 : 17, weight: .semibold))
            .foregroundStyle(theme.surface)
            .frame(width: 34, height: 30)
            .background(
                RoundedRectangle(cornerRadius: PPCommandDeckMetrics.tileCornerRadius, style: .continuous)
                    .fill(theme.createTint)
            )
    }

    private var inactiveInk: Color {
        if contrast == .increased {
            return colorScheme == .dark ? Color.white : Color.ppTextPrimary
        }
        return theme.inactiveInk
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
    let theme: PPCommandDeckTheme
    let onTap: () -> Void

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.colorSchemeContrast)
    private var contrast

    @Environment(\.dynamicTypeSize)
    private var dynamicTypeSize

    @Environment(\.accessibilityReduceMotion)
    private var reduceMotion

    var body: some View {
        Button(action: onTap) {
            labelContent
                .frame(minWidth: PPCommandDeckMetrics.minimumTouchWidth, maxWidth: .infinity)
                .frame(height: PPCommandDeckMetrics.tileHeight)
                .overlay(alignment: .top) {
                    UnevenRoundedRectangle(
                        bottomLeadingRadius: 2,
                        bottomTrailingRadius: 2
                    )
                    .fill(contrast == .increased ? Color.ppTextPrimary : theme.accent)
                    .frame(width: PPCommandDeckMetrics.activeRailWidth,
                           height: PPCommandDeckMetrics.activeRailHeight)
                    .opacity(isSelected ? 1 : 0)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: isSelected)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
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

    /// The system large-content viewer supplies full labels when a destination
    /// cannot fit its navigation slot. The accessibility environment remains
    /// uncapped so the viewer can present the user's full preferred text size.
    private var showsLabel: Bool {
        dynamicTypeSize < .xxxLarge
    }

    @ViewBuilder
    private var labelContent: some View {
        if showsLabel {
            ViewThatFits(in: .horizontal) {
                fullLabel
                icon
            }
            .foregroundStyle(ink)
        } else {
            icon
                .foregroundStyle(ink)
        }
    }

    private var fullLabel: some View {
        VStack(spacing: PPCommandDeckMetrics.labelSpacing) {
            icon
            Text(tab.title)
                .font(
                    isSelected
                        ? PPFont.bold(PPCommandDeckMetrics.labelPointSize)
                        : PPFont.medium(PPCommandDeckMetrics.labelPointSize)
                )
                .lineLimit(1)
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    @ViewBuilder
    private var iconBase: some View {
        Image(
            systemName: isSelected
                ? tab.selectedSystemImage
                : tab.systemImage
        )
        .font(
            .system(
                size: dynamicTypeSize.isAccessibilitySize ? 24 : PPCommandDeckMetrics.iconPointSize,
                weight: isSelected ? .semibold : .regular
            )
        )
    }

    private var icon: some View {
        iconBase
            .contentTransition(.opacity)
            .frame(width: 28, height: 24)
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
                reduceMotion ? nil : .snappy(duration: 0.24),
                value: unreadChats
            )
    }

    private var ink: Color {
        if isSelected {
            // The rail carries brand color; selected text uses the stronger
            // semantic foreground for legibility in both appearances.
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
                reduceMotion ? nil : .easeOut(duration: 0.12),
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
#Preview("Command Deck — AX5") {
    PPCommandDeckPreviewHost()
        .environment(\.layoutDirection, .rightToLeft)
        .environment(\.dynamicTypeSize, .accessibility5)
}
#endif
