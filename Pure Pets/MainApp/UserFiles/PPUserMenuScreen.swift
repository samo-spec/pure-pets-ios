//
//  PPUserMenuScreen.swift
//  Pure Pets
//
//  Created for PurePets Category-Defining iOS & iPadOS Experience.
//

import SwiftUI
import UIKit

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - 1. STRICT TYPOGRAPHY MANDATE (100% BEIRUTI)
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

public enum PPUserMenuFont {
    public static func bold(size: CGFloat, relativeTo textStyle: Font.TextStyle = .body) -> Font {
        .custom("Beiruti-Bold", size: size, relativeTo: textStyle)
    }
    public static func medium(size: CGFloat, relativeTo textStyle: Font.TextStyle = .body) -> Font {
        .custom("Beiruti-Medium", size: size, relativeTo: textStyle)
    }
    public static func regular(size: CGFloat, relativeTo textStyle: Font.TextStyle = .body) -> Font {
        .custom("Beiruti-Regular", size: size, relativeTo: textStyle)
    }
    public static func black(size: CGFloat, relativeTo textStyle: Font.TextStyle = .body) -> Font {
        .custom("Beiruti-Black", size: size, relativeTo: textStyle)
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - 1.1 DYNAMIC LOCALIZATION HELPER
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

@inline(__always)
private func loc(_ key: String, alter: String? = nil) -> String {
    Language.get(key, alter: alter ?? key) ?? (alter ?? key)
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - 2. ACTION ENUM & PROTOCOL
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

@objc public enum PPUserMenuActionType: Int {
    case profile = 0
    case login
    case favorites
    case myAds
    case cart
    case purchased
    case orders
    case production
    case settings
    case support
    case logout
    case pureLens
    case toggleAppearance
    case switchLanguage
    case requestNotifications
    case requestLocation
    case setBrandAccentColors
    case setCategoryAccentColors
}

@objc public protocol PPUserMenuHostingDelegate: AnyObject {
    func userMenuDidSelectAction(_ action: PPUserMenuActionType)
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - 3. OBSERVABLE STATE MODEL
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

public final class PPUserMenuState: ObservableObject {
    @Published public var isLoggedIn: Bool = false
    @Published public var displayName: String = ""
    @Published public var metaInfo: String = ""
    @Published public var avatarURL: URL? = nil
    @Published public var cartCount: Int = 0
    @Published public var activeOrdersCount: Int = 0
    @Published public var favoritesCount: Int = 0
    @Published public var myAdsCount: Int = 0
    @Published public var isProductionActive: Bool = false
    
    // Quick Access Settings States
    @Published public var appearanceTitleKey: String = "DarkMode"
    @Published public var appearanceIcon: String = "moon.fill"
    @Published public var appearanceTint: Color = .indigo
    @Published public var isArabic: Bool = true
    @Published public var languageCode: String = "ar"
    @Published public var languageTitleKey: String = "English"
    @Published public var notificationsAuthorized: Bool = false
    @Published public var usesCategoryAccentColors: Bool = false
    @Published public var countryCode: String = "QA"
    @Published public var countryFlag: String = "🇶🇦"
    
    // Telemetry & States
    @Published public var isLoading: Bool = false
    @Published public var isOffline: Bool = false
    @Published public var recentOrderStep: Int = 2 // 0: Placed, 1: Confirmed, 2: Preparing, 3: In Transit, 4: Delivered
    @Published public var hasActiveInFlightOrder: Bool = true

    public init() {
        let arabic = Language.isRTL()
        self.isArabic = arabic
        self.languageCode = Language.currentLanguageCode() ?? (arabic ? "ar" : "en")
        self.languageTitleKey = arabic ? "English" : "Arabic"
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - 4. CARD INTERACTION BUTTON STYLE
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

private enum PPMenuSurfaceTokens {
    static let card: CGFloat = PPCorner.medium
    static let icon: CGFloat = PPCorner.small
    static let horizontal: CGFloat = 20
}

struct PPMenuCardButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var scaleAmount: CGFloat = 0.975
    
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? scaleAmount : 1.0)
            .opacity(configuration.isPressed ? 0.92 : 1.0)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: configuration.isPressed)
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - 5. SHARED COMPONENTS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

/// Avatar view with concentric status rings and fallback initials
struct PPUserAvatarView: View {
    let url: URL?
    let name: String
    let isLoggedIn: Bool
    let size: CGFloat

    var body: some View {
        ZStack {
            // Concentric aura ring
            Circle()
                .stroke(
                    LinearGradient(
                        colors: isLoggedIn
                            ? [Color.ppPrimary.opacity(0.8), Color.ppPrimary.opacity(0.2)]
                            : [Color.ppWarning.opacity(0.6), Color.ppWarning.opacity(0.1)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 2.5
                )
                .frame(width: size + 8, height: size + 8)

            // Inner image or fallback
            Group {
                if let url = url, !url.absoluteString.isEmpty {
                    AsyncImage(url: url) { phase in
                        switch phase {
                        case .success(let image):
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        default:
                            fallbackInitialsView
                        }
                    }
                } else {
                    fallbackInitialsView
                }
            }
            .frame(width: size, height: size)
            .clipShape(Circle())
            
            // Status dot pill
            Circle()
                .fill(isLoggedIn ? Color.ppSuccess : Color.ppWarning)
                .frame(width: max(10, size * 0.16), height: max(10, size * 0.16))
                .overlay(Circle().stroke(Color.ppSurfaceElevated, lineWidth: 2))
                .offset(x: size * 0.35, y: size * 0.35)
        }
    }

    private var fallbackInitialsView: some View {
        ZStack {
            LinearGradient(
                colors: [Color.ppPrimary.opacity(0.18), Color.ppPrimary.opacity(0.08)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Text(initials(from: name))
                .font(PPUserMenuFont.bold(size: size * 0.38, relativeTo: .title3))
                .foregroundColor(Color.ppPrimary)
        }
    }

    private func initials(from text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "PP" }
        let components = trimmed.components(separatedBy: " ")
        if components.count >= 2, let first = components.first?.first, let second = components[1].first {
            return "\(first)\(second)"
        }
        return String(trimmed.prefix(2)).uppercased()
    }
}

/// Tactile 2x2 Quick Access Sensory Tile
struct PPQuickAccessTile: View {
    let icon: String
    let title: String
    let subtitle: String
    let tint: Color
    let action: () -> Void

    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: icon)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(tint)
                        .frame(width: 32, height: 32)
                        .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: PPMenuSurfaceTokens.icon, style: .continuous))
                        .accessibilityHidden(true)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.forward")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Color.ppTextSecondary)
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: subtitle)
                        .font(PPUserMenuFont.regular(size: 12, relativeTo: .caption))
                        .foregroundStyle(Color.ppTextSecondary)
                    Text(verbatim: title)
                        .font(PPUserMenuFont.bold(size: 17, relativeTo: .headline))
                        .foregroundStyle(Color.ppTextPrimary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 92, alignment: .leading)
            .background(Color.ppSurfaceElevated, in: RoundedRectangle(cornerRadius: PPMenuSurfaceTokens.card, style: .continuous))
            .overlay {
                if contrast == .increased {
                    RoundedRectangle(cornerRadius: PPMenuSurfaceTokens.card, style: .continuous)
                        .strokeBorder(Color.ppTextSecondary, lineWidth: 1)
                        .allowsHitTesting(false)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: PPMenuSurfaceTokens.card, style: .continuous))
        }
        .buttonStyle(PPMenuCardButtonStyle())
        .accessibilityElement(children: .combine)
    }
}

/// One persisted accent choice shared by Home and marketplace surfaces.
/// The selector is intentionally brand-led; category mode is previewed as a
/// palette, while selected controls retain a stable Pure Pets interaction color.
struct PPMarketplaceAccentModeControl: View {
    let usesCategoryColors: Bool
    let onSelect: (Bool) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(loc("user_menu_color_system_title"))
                        .font(PPUserMenuFont.bold(size: 16, relativeTo: .headline))
                        .foregroundStyle(Color.ppTextPrimary)
                    Text(loc("user_menu_color_system_scope"))
                        .font(PPUserMenuFont.regular(size: 12.5, relativeTo: .footnote))
                        .foregroundStyle(Color.ppTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Image(systemName: "paintpalette.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color.ppPrimary)
                    .frame(width: 42, height: 42)
                    .background(Color.ppPrimary.opacity(0.09), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .accessibilityHidden(true)
            }

            Group {
                if typeSize.isAccessibilitySize {
                    VStack(spacing: 8) {
                        option(isCategory: false)
                        option(isCategory: true)
                    }
                } else {
                    HStack(spacing: 8) {
                        option(isCategory: false)
                        option(isCategory: true)
                    }
                }
            }

            HStack(alignment: .top, spacing: 7) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.ppPrimary)
                    .padding(.top, 1)
                    .accessibilityHidden(true)
                Text(loc("user_menu_color_system_saved"))
                    .font(PPUserMenuFont.regular(size: 11.5, relativeTo: .caption))
                    .foregroundStyle(Color.ppTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.ppSurfaceElevated, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(
                    Color.ppSurfaceBorder.opacity(contrast == .increased ? 1 : 0.78),
                    lineWidth: contrast == .increased ? 1 : 0.8
                )
                .allowsHitTesting(false)
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: usesCategoryColors)
        .accessibilityElement(children: .contain)
    }

    private func option(isCategory: Bool) -> some View {
        let selected = usesCategoryColors == isCategory
        let titleKey = isCategory
            ? "settings_marketplace_accent_main_kind"
            : "settings_marketplace_accent_brand"
        let detailKey = isCategory
            ? "settings_marketplace_accent_main_kind_desc"
            : "settings_marketplace_accent_brand_desc"

        return Button {
            guard !selected else { return }
            onSelect(isCategory)
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 5) {
                    if isCategory {
                        categorySwatches
                    } else {
                        Circle()
                            .fill(Color.ppPrimary)
                            .frame(width: 11, height: 11)
                            .accessibilityHidden(true)
                    }
                    Spacer(minLength: 0)
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Color.ppPrimary)
                            .accessibilityHidden(true)
                    }
                }
                Text(loc(titleKey))
                    .font(PPUserMenuFont.bold(size: 14, relativeTo: .subheadline))
                    .foregroundStyle(Color.ppTextPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(loc(detailKey))
                    .font(PPUserMenuFont.regular(size: 11.5, relativeTo: .caption))
                    .foregroundStyle(Color.ppTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(11)
            .frame(maxWidth: .infinity, minHeight: 90, alignment: .leading)
            .background(
                selected ? Color.ppPrimary.opacity(0.065) : Color.ppBackground.opacity(0.62),
                in: RoundedRectangle(cornerRadius: 15, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .strokeBorder(
                        selected ? Color.ppPrimary.opacity(0.52) : Color.ppSurfaceBorder,
                        lineWidth: selected ? 1.35 : 0.8
                    )
                    .allowsHitTesting(false)
            }
            .contentShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        }
        .buttonStyle(PPMenuCardButtonStyle(scaleAmount: 0.985))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(loc(titleKey))
        .accessibilityValue(selected
            ? loc("user_menu_color_system_selected")
            : loc("user_menu_color_system_not_selected"))
        .accessibilityHint(loc("user_menu_color_system_hint"))
    }

    private var categorySwatches: some View {
        HStack(spacing: 4) {
            Circle().fill(Color.ppSoftRose)
            Circle().fill(Color.ppQuickActionServices)
            Circle().fill(Color.ppMineralBeige)
            Circle().fill(Color.ppInfo)
        }
        .frame(width: 58, height: 11)
        .accessibilityHidden(true)
    }
}

/// High-Craft Interactive Activity Card
struct PPActivityMenuRow: View {
    let icon: String
    let titleKey: String
    let subtitleKey: String
    let tint: Color
    var badgeCount: Int = 0
    var badgeText: String? = nil
    var isDestructive: Bool = false
    var grouped = false
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Button(action: {
            UIImpactFeedbackGenerator(style: isDestructive ? .medium : .light).impactOccurred()
            action()
        }) {
            HStack(spacing: 14) {
                // Icon Plate
                ZStack {
                    RoundedRectangle(cornerRadius: PPMenuSurfaceTokens.icon, style: .continuous)
                        .fill(tint.opacity(isDestructive ? 0.12 : 0.13))
                        .frame(width: 36, height: 36)

                    Image(systemName: icon)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(tint)
                }

                // Title & Subtitle Stack
                VStack(alignment: .leading, spacing: 3) {
                    Text(loc(titleKey))
                        .font(PPUserMenuFont.bold(size: 16, relativeTo: .headline))
                        .foregroundColor(isDestructive ? Color.ppError : Color.ppTextPrimary)
                        .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                        .minimumScaleFactor(0.85)

                    Text(loc(subtitleKey))
                        .font(PPUserMenuFont.regular(size: 12.5, relativeTo: .footnote))
                        .foregroundColor(isDestructive ? Color.ppError.opacity(0.7) : Color.ppTextSecondary)
                        .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                        .minimumScaleFactor(0.85)
                }

                Spacer(minLength: 8)

                // Optional Telemetry Badge
                if let badgeText = badgeText, !badgeText.isEmpty {
                    Text(badgeText)
                        .font(PPUserMenuFont.bold(size: 11.5, relativeTo: .caption))
                        .foregroundColor(tint)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3.5)
                        .background(
                            Capsule().fill(tint.opacity(0.12))
                        )
                } else if badgeCount > 0 {
                    Text("\(badgeCount)")
                        .font(PPUserMenuFont.bold(size: 12, relativeTo: .caption))
                        .foregroundColor(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2.5)
                        .background(
                            Capsule().fill(tint)
                        )
                }

                // Directional Chevron
                if !isDestructive {
                    Image(systemName: "chevron.forward")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Color.ppTextTertiary)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(minHeight: 56)
            .background {
                if !grouped {
                    RoundedRectangle(cornerRadius: PPMenuSurfaceTokens.card, style: .continuous)
                        .fill(Color.ppSurfaceElevated)
                        .overlay {
                            if contrast == .increased {
                                RoundedRectangle(cornerRadius: PPMenuSurfaceTokens.card, style: .continuous)
                                    .strokeBorder(Color.ppTextSecondary, lineWidth: 1)
                            }
                        }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PPMenuCardButtonStyle())
        .accessibilityElement(children: .combine)
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - 6. DEDICATED IPHONE ARCHITECTURE (THUMB-ZONE)
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

private struct PPUserMenuIdentityHeader: View {
    @ObservedObject var state: PPUserMenuState
    let onAction: (PPUserMenuActionType) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorSchemeContrast) private var contrast

    private var accountTitle: String {
        state.displayName.isEmpty ? "PurePets" : state.displayName
    }

    private var detail: String {
        state.metaInfo.isEmpty
            ? loc(state.isLoggedIn ? "user_menu_subtitle" : "user_menu_guest_subtitle")
            : state.metaInfo
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: PPSpace.md) {
                    portrait
                    identity
                }
            } else {
                HStack(alignment: .center, spacing: PPSpace.base) {
                    portrait
                    identity
                }
            }

            Divider().accessibilityHidden(true)
            accountAction
        }
        .padding(PPSpace.base)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: PPMenuSurfaceTokens.card, style: .continuous)
                .fill(Color.ppSurfaceElevated)
        }
        .overlay {
            if contrast == .increased {
                RoundedRectangle(cornerRadius: PPMenuSurfaceTokens.card, style: .continuous)
                    .strokeBorder(Color.ppTextSecondary, lineWidth: 1)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var portrait: some View {
        let shape = RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous)
        return Group {
            if let url = state.avatarURL, !url.absoluteString.isEmpty, state.isLoggedIn {
                AsyncImage(url: url) { phase in
                    if case .success(let image) = phase {
                        image.resizable().scaledToFill()
                    } else {
                        portraitFallback
                    }
                }
            } else {
                portraitFallback
            }
        }
        .frame(width: 60, height: 60)
        .clipShape(shape)
        .accessibilityHidden(true)
    }

    private var portraitFallback: some View {
        ZStack {
            Color.ppPrimary.opacity(0.10)
            if state.isLoggedIn {
                let initials = accountTitle.split(whereSeparator: { $0.isWhitespace })
                    .prefix(2).compactMap(\.first).map(String.init).joined()
                Text(verbatim: initials.isEmpty ? "PP" : initials.uppercased())
                    .font(PPUserMenuFont.bold(size: 28, relativeTo: .title2))
                    .foregroundStyle(Color.ppTextPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            } else {
                Image(systemName: "person.crop.circle")
                    .font(.system(size: 32, weight: .regular))
                    .foregroundStyle(Color.ppTextPrimary)
            }
        }
    }

    private var identity: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(loc(state.isLoggedIn ? "user_menu_signed_in_eyebrow" : "user_menu_guest_eyebrow"))
                .font(PPUserMenuFont.medium(size: 13, relativeTo: .caption))
                .foregroundStyle(Color.ppTextSecondary)

            Text(verbatim: accountTitle)
                .font(PPUserMenuFont.bold(size: 24, relativeTo: .title2))
                .foregroundStyle(Color.ppTextPrimary)
                .accessibilityAddTraits(.isHeader)

            Text(verbatim: detail)
                .font(PPUserMenuFont.regular(size: 14, relativeTo: .footnote))
                .foregroundStyle(Color.ppTextSecondary)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var accountAction: some View {
        Button {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            onAction(state.isLoggedIn ? .profile : .login)
        } label: {
            HStack(spacing: PPSpace.sm) {
                Image(systemName: state.isLoggedIn ? "square.and.pencil" : "person.crop.circle.badge.plus")
                    .font(.system(size: 16, weight: .medium))
                    .accessibilityHidden(true)

                Text(loc(state.isLoggedIn ? "user_menu_profile_action" : "user_menu_login_action"))
                    .font(PPUserMenuFont.bold(size: 16, relativeTo: .body))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "chevron.forward")
                    .font(.system(size: 12, weight: .semibold))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(Color.ppTextPrimary)
            .padding(.horizontal, PPSpace.xs)
            .padding(.vertical, PPSpace.xxs)
            .frame(minHeight: 44)
            .background {
                RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous)
                    .fill(Color.ppPrimary.opacity(0.04))
            }
            .overlay {
                if contrast == .increased {
                    RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous)
                        .strokeBorder(Color.ppTextSecondary, lineWidth: 1)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct PPUserMenuPhoneView: View {
    @ObservedObject var state: PPUserMenuState
    let onAction: (PPUserMenuActionType) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorSchemeContrast) private var contrast

    private var quickColumns: [GridItem] {
        typeSize.isAccessibilitySize
            ? [GridItem(.flexible())]
            : [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 16) {
                // Offline Notice Pill if applicable
                if state.isOffline {
                    HStack(spacing: 8) {
                        Image(systemName: "wifi.slash")
                            .font(.system(size: 13, weight: .semibold))
                        Text(loc("user_menu_offline_pill"))
                            .font(PPUserMenuFont.medium(size: 12.5, relativeTo: .caption))
                        Spacer()
                        Button(action: { onAction(.profile) }) {
                            Text(loc("user_menu_retry_action"))
                                .font(PPUserMenuFont.bold(size: 12, relativeTo: .caption))
                                .underline()
                        }
                    }
                    .foregroundColor(Color.ppWarning)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(
                        Capsule().fill(Color.ppWarning.opacity(0.12))
                    )
                    .padding(.horizontal, 20)
                }

                // 1. Hero Identity Vitrine Card
                heroProfileVitrine

                // 2. Experience Controls + Quick Access Matrix
                quickAccessMatrix

                // 4. Activity Ecosystem Section
                activitySection

                // 5. Tools & Account Safety Section
                toolsSection

                // Bottom safe inset padding
                Spacer(minLength: 36)
            }
            .padding(.top, 10)
        }
        .background(Color.ppBackground.ignoresSafeArea())
    }

    // Identity Folio — account identity and its single existing action.
    private var heroProfileVitrine: some View {
        PPUserMenuIdentityHeader(state: state, onAction: onAction)
            .padding(.horizontal, PPSpace.lg)
    }

    // Experience controls and compact quick actions
    private var quickAccessMatrix: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(loc("user_menu_quick_access_title"))
                .font(PPUserMenuFont.bold(size: 14, relativeTo: .footnote))
                .foregroundColor(Color.ppTextSecondary)
                .padding(.horizontal, 24)

            LazyVGrid(columns: quickColumns, spacing: 8) {
                // Appearance Tile
                PPQuickAccessTile(
                    icon: state.appearanceIcon,
                    title: loc(state.appearanceTitleKey),
                    subtitle: loc("quick_access_desc_appearance"),
                    tint: state.appearanceTint
                ) {
                    onAction(.toggleAppearance)
                }

                // Language Tile
                PPQuickAccessTile(
                    icon: "globe.central.south.asia",
                    title: loc(state.languageTitleKey),
                    subtitle: loc("quick_access_desc_language"),
                    tint: state.isArabic ? Color.ppInfo : Color.ppSuccess
                ) {
                    onAction(.switchLanguage)
                }

                // Notifications Tile
                PPQuickAccessTile(
                    icon: "bell.fill",
                    title: state.notificationsAuthorized ? loc("settings_studio_notifications_enabled") : loc("user_menu_quick_access_alerts", alter: "Allow Alerts"),
                    subtitle: loc("quick_access_desc_notifications"),
                    tint: state.notificationsAuthorized ? Color.ppSuccess : Color.ppError
                ) {
                    onAction(.requestNotifications)
                }

                // Location Tile
                PPQuickAccessTile(
                    icon: "location.fill",
                    title: "\(state.countryFlag) \(state.countryCode)",
                    subtitle: loc("quick_access_desc_location"),
                    tint: Color.ppCareAccent
                ) {
                    onAction(.requestLocation)
                }
            }
            .padding(.horizontal, 20)

            PPMarketplaceAccentModeControl(
                usesCategoryColors: state.usesCategoryAccentColors
            ) { usesCategoryColors in
                onAction(usesCategoryColors ? .setCategoryAccentColors : .setBrandAccentColors)
            }
            .padding(.horizontal, 20)
        }
    }

    // Activity Section
    private var activitySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(loc("user_menu_activity_section"))
                .font(PPUserMenuFont.bold(size: 14, relativeTo: .footnote))
                .foregroundColor(Color.ppTextSecondary)
                .padding(.horizontal, 24)

            VStack(spacing: 0) {
                // Cart
                PPActivityMenuRow(
                    icon: "cart.fill",
                    titleKey: "Cart",
                    subtitleKey: "user_menu_cart_subtitle",
                    tint: Color.ppSuccess,
                    badgeCount: state.cartCount,
                    grouped: true
                ) {
                    onAction(.cart)
                }
                menuRowDivider
                // Order History
                PPActivityMenuRow(
                    icon: "bag.fill",
                    titleKey: "OrderHistory",
                    subtitleKey: "user_menu_orders_subtitle",
                    tint: Color.ppPrimary,
                    badgeCount: state.activeOrdersCount,
                    grouped: true
                ) {
                    onAction(.orders)
                }
                menuRowDivider
                // Favorites
                PPActivityMenuRow(
                    icon: "star.fill",
                    titleKey: "showfav",
                    subtitleKey: "user_menu_favorites_subtitle",
                    tint: Color.ppWarning,
                    badgeCount: state.favoritesCount,
                    grouped: true
                ) {
                    onAction(.favorites)
                }
                menuRowDivider
                // My Ads
                PPActivityMenuRow(
                    icon: "circle.hexagonpath.fill",
                    titleKey: "myadsTitle",
                    subtitleKey: "user_menu_ads_subtitle",
                    tint: Color.purple,
                    badgeCount: state.myAdsCount,
                    grouped: true
                ) {
                    onAction(.myAds)
                }
                menuRowDivider
                // Purchased Items
                PPActivityMenuRow(
                    icon: "bag.badge.plus",
                    titleKey: "purchased_profile_menu_title",
                    subtitleKey: "user_menu_purchased_subtitle",
                    tint: Color.ppInfo,
                    grouped: true
                ) {
                    onAction(.purchased)
                }

                // Production (if active)
                if state.isProductionActive {
                    menuRowDivider
                    PPActivityMenuRow(
                        icon: "doc.on.doc.fill",
                        titleKey: "showProdection",
                        subtitleKey: "user_menu_production_subtitle",
                        tint: Color.orange,
                        grouped: true
                    ) {
                        onAction(.production)
                    }
                }
            }
            .background { menuGroupedSurface }
            .padding(.horizontal, PPMenuSurfaceTokens.horizontal)
        }
    }

    // Tools & Security Section
    private var toolsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(loc("user_menu_tools_section"))
                .font(PPUserMenuFont.bold(size: 14, relativeTo: .footnote))
                .foregroundColor(Color.ppTextSecondary)
                .padding(.horizontal, 24)

            VStack(spacing: 0) {
                // Settings
                PPActivityMenuRow(
                    icon: "gearshape.fill",
                    titleKey: "Setting",
                    subtitleKey: "user_menu_settings_subtitle",
                    tint: Color.gray,
                    grouped: true
                ) {
                    onAction(.settings)
                }
                menuRowDivider
                // Support & Location
                PPActivityMenuRow(
                    icon: "person.crop.circle.badge.questionmark",
                    titleKey: "supprot",
                    subtitleKey: "user_menu_support_subtitle",
                    tint: Color.ppCareAccent,
                    grouped: true
                ) {
                    onAction(.support)
                }

                // Logout (if logged in)
                if state.isLoggedIn {
                    menuRowDivider
                    PPActivityMenuRow(
                        icon: "rectangle.portrait.and.arrow.right",
                        titleKey: "logout",
                        subtitleKey: "user_menu_logout_subtitle",
                        tint: Color.ppError,
                        isDestructive: true,
                        grouped: true
                    ) {
                        onAction(.logout)
                    }
                }
            }
            .background { menuGroupedSurface }
            .padding(.horizontal, PPMenuSurfaceTokens.horizontal)
        }
    }
    private var menuRowDivider: some View {
        Divider().padding(.leading, 64).accessibilityHidden(true)
    }

    private var menuGroupedSurface: some View {
        RoundedRectangle(cornerRadius: PPMenuSurfaceTokens.card, style: .continuous)
            .fill(Color.ppSurfaceElevated)
            .overlay {
                if contrast == .increased {
                    RoundedRectangle(cornerRadius: PPMenuSurfaceTokens.card, style: .continuous)
                        .strokeBorder(Color.ppTextSecondary, lineWidth: 1)
                }
            }
            .allowsHitTesting(false)
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - 7. DEDICATED IPADOS ARCHITECTURE (SPATIAL WORKBENCH)
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

struct PPUserMenuPadView: View {
    @ObservedObject var state: PPUserMenuState
    let onAction: (PPUserMenuActionType) -> Void

    var body: some View {
        GeometryReader { geo in
            let totalWidth = geo.size.width
            let isWide = totalWidth >= 960
            let sidebarWidth: CGFloat = isWide
                ? min(340, max(300, totalWidth * 0.30))
                : min(310, max(285, totalWidth * 0.36))
            let workspaceWidth = max(320, totalWidth - sidebarWidth - 1)

            HStack(spacing: 0) {
                // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
                // 1. LEADING COMMAND COLUMN (SPATIAL SIDEBAR)
                // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 20) {
                        // Master Profile Vitrine
                        padProfileVitrine

                        // Quick Access Sensory Matrix (4 Tactile Tiles)
                        padQuickAccessMatrix(sidebarWidth: sidebarWidth)

                        // Pinned System Tools & Safety
                        padToolsCard

                        // Studio Craft Branding Footer
                        padFooterBranding

                        Spacer(minLength: 28)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 24)
                }
                .frame(width: sidebarWidth)
                .background(Color.ppSurfaceBase.ignoresSafeArea())

                // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
                // 2. EXPLICIT SEPARATION DIVIDER (RTL & LTR SAFE)
                // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
                Rectangle()
                    .fill(Color.ppSurfaceBorder)
                    .frame(width: 1)
                    .ignoresSafeArea()

                // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
                // 3. TRAILING SPATIAL WORKSPACE (FLUID CANVAS)
                // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 22) {
                        // Workspace Header Bar
                        padWorkspaceHeader

                        // Telemetry Metric Deck (Adaptive: 2x2 or 4x1)
                        padTelemetryDeck(workspaceWidth: workspaceWidth)

                        // Live Order Tracker Command Unit (Adaptive: Spatial Card or Stepper)
                        padOrderTrackerSection(workspaceWidth: workspaceWidth)

                        // Activity & Commerce Services Deck (Adaptive: 1-col or 2-col)
                        padActivityDeck(workspaceWidth: workspaceWidth)

                        Spacer(minLength: 40)
                    }
                    .padding(.horizontal, isWide ? 28 : 22)
                    .padding(.vertical, 24)
                }
                .frame(width: workspaceWidth)
                .background(Color.ppBackground.ignoresSafeArea())
            }
        }
    }

    // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    // MARK: - WORKSPACE HEADER BAR
    // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

    private var padWorkspaceHeader: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(loc("user_menu_ipad_dashboard_title"))
                    .font(PPUserMenuFont.bold(size: 26, relativeTo: .title))
                    .foregroundColor(Color.ppTextPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)

                Text(loc("user_menu_ipad_dashboard_subtitle"))
                    .font(PPUserMenuFont.regular(size: 13.5, relativeTo: .subheadline))
                    .foregroundColor(Color.ppTextSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            Spacer()

            // Live Status Pill
            HStack(spacing: 6) {
                Circle()
                    .fill(state.isOffline ? Color.ppWarning : Color.ppSuccess)
                    .frame(width: 8, height: 8)
                Text(state.isOffline
                     ? loc("user_menu_offline_pill")
                     : loc("user_menu_profile_status_ready"))
                    .font(PPUserMenuFont.medium(size: 12, relativeTo: .caption))
                    .foregroundColor(Color.ppTextSecondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Capsule().fill(Color.ppSurfaceElevated))
            .overlay(Capsule().strokeBorder(Color.ppSurfaceBorder, lineWidth: 0.8))
        }
    }

    // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    // MARK: - SIDEBAR PROFILE VITRINE
    // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

    private var padProfileVitrine: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color.ppSurfaceElevated,
                            Color.ppWarmPorcelain.opacity(0.85)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .strokeBorder(Color.ppSurfaceBorder, lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(0.04), radius: 14, x: 0, y: 5)

            VStack(spacing: 14) {
                PPUserAvatarView(
                    url: state.avatarURL,
                    name: state.displayName,
                    isLoggedIn: state.isLoggedIn,
                    size: 80
                )

                VStack(spacing: 4) {
                    Text(state.displayName.isEmpty ? "PurePets" : state.displayName)
                        .font(PPUserMenuFont.bold(size: 20, relativeTo: .title2))
                        .foregroundColor(Color.ppTextPrimary)
                        .multilineTextAlignment(.center)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)

                    Text(state.isLoggedIn
                         ? loc("user_menu_member_verified")
                         : loc("user_menu_member_guest"))
                        .font(PPUserMenuFont.bold(size: 11, relativeTo: .caption))
                        .foregroundColor(state.isLoggedIn ? Color.ppPrimary : Color.ppWarning)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3)
                        .background(
                            Capsule().fill((state.isLoggedIn ? Color.ppPrimary : Color.ppWarning).opacity(0.12))
                        )

                    Text(state.metaInfo.isEmpty
                         ? (state.isLoggedIn
                            ? loc("user_menu_subtitle")
                            : loc("user_menu_guest_subtitle"))
                         : state.metaInfo)
                        .font(PPUserMenuFont.regular(size: 12, relativeTo: .footnote))
                        .foregroundColor(Color.ppTextSecondary)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                        .padding(.top, 2)
                }

                Button(action: {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    onAction(state.isLoggedIn ? .profile : .login)
                }) {
                    HStack(spacing: 8) {
                        Image(systemName: state.isLoggedIn ? "square.and.pencil" : "person.crop.circle.badge.plus")
                            .font(.system(size: 14, weight: .bold))
                        Text(state.isLoggedIn
                             ? loc("user_menu_profile_action")
                             : loc("user_menu_login_action"))
                            .font(PPUserMenuFont.bold(size: 13.5, relativeTo: .subheadline))
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(
                        LinearGradient(
                            colors: [Color.ppPrimary, Color.ppPressedAction],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(PPMenuCardButtonStyle())
                .hoverEffect(.lift)
            }
            .padding(18)
        }
    }

    // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    // MARK: - SIDEBAR QUICK ACCESS MATRIX
    // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

    private func padQuickAccessMatrix(sidebarWidth: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(loc("user_menu_quick_access_title"))
                .font(PPUserMenuFont.bold(size: 13, relativeTo: .footnote))
                .foregroundColor(Color.ppTextSecondary)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                padQuickAccessTile(
                    icon: state.appearanceIcon,
                    title: loc(state.appearanceTitleKey),
                    subtitle: loc("quick_access_desc_appearance"),
                    tint: state.appearanceTint
                ) {
                    onAction(.toggleAppearance)
                }

                padQuickAccessTile(
                    icon: "globe.central.south.asia",
                    title: loc(state.languageTitleKey),
                    subtitle: loc("quick_access_desc_language"),
                    tint: state.isArabic ? Color.ppInfo : Color.ppSuccess
                ) {
                    onAction(.switchLanguage)
                }

                padQuickAccessTile(
                    icon: "bell.fill",
                    title: loc("user_menu_quick_access_alerts", alter: "Allow Alerts"),
                    subtitle: loc("quick_access_desc_notifications"),
                    tint: Color.ppError
                ) {
                    onAction(.requestNotifications)
                }

                padQuickAccessTile(
                    icon: "location.fill",
                    title: "\(state.countryFlag) \(state.countryCode)",
                    subtitle: loc("quick_access_desc_location"),
                    tint: Color.ppCareAccent
                ) {
                    onAction(.requestLocation)
                }
            }

            PPMarketplaceAccentModeControl(
                usesCategoryColors: state.usesCategoryAccentColors
            ) { usesCategoryColors in
                onAction(usesCategoryColors ? .setCategoryAccentColors : .setBrandAccentColors)
            }
        }
    }

    private func padQuickAccessTile(icon: String, title: String, subtitle: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        }) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    ZStack {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(tint.opacity(0.14))
                            .frame(width: 36, height: 36)
                        Image(systemName: icon)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(tint)
                    }
                    Spacer(minLength: 0)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(PPUserMenuFont.bold(size: 13, relativeTo: .subheadline))
                        .foregroundColor(Color.ppTextPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)

                    Text(subtitle)
                        .font(PPUserMenuFont.regular(size: 10.5, relativeTo: .caption2))
                        .foregroundColor(Color.ppTextSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.ppSurfaceElevated)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(Color.ppSurfaceBorder, lineWidth: 0.8)
                    )
                    .shadow(color: Color.black.opacity(0.035), radius: 8, x: 0, y: 3)
            )
        }
        .buttonStyle(PPMenuCardButtonStyle())
        .hoverEffect(.highlight)
    }

    // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    // MARK: - SIDEBAR TOOLS & BRANDING
    // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

    private var padToolsCard: some View {
        VStack(spacing: 8) {
            PPActivityMenuRow(
                icon: "gearshape.fill",
                titleKey: "Setting",
                subtitleKey: "user_menu_settings_subtitle",
                tint: Color.gray
            ) {
                onAction(.settings)
            }
            .hoverEffect(.highlight)

            PPActivityMenuRow(
                icon: "person.crop.circle.badge.questionmark",
                titleKey: "supprot",
                subtitleKey: "user_menu_support_subtitle",
                tint: Color.ppCareAccent
            ) {
                onAction(.support)
            }
            .hoverEffect(.highlight)

            if state.isLoggedIn {
                PPActivityMenuRow(
                    icon: "rectangle.portrait.and.arrow.right",
                    titleKey: "logout",
                    subtitleKey: "user_menu_logout_subtitle",
                    tint: Color.ppError,
                    isDestructive: true
                ) {
                    onAction(.logout)
                }
                .hoverEffect(.highlight)
            }
        }
    }

    private var padFooterBranding: some View {
        VStack(spacing: 4) {
            Text(state.isArabic ? "بيور بيتس · عالم متكامل لرعاية أليفك" : "PurePets · Category-Defining Pet Platform")
                .font(PPUserMenuFont.medium(size: 11, relativeTo: .caption2))
                .foregroundColor(Color.ppTextTertiary)
                .multilineTextAlignment(.center)
            Text(state.isArabic ? "الإصدار 6.0 · تجربة آيباد المتطورة" : "Version 6.0 · NextGen iPadOS")
                .font(PPUserMenuFont.regular(size: 10, relativeTo: .caption2))
                .foregroundColor(Color.ppTextTertiary.opacity(0.8))
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
    }

    // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    // MARK: - TELEMETRY METRIC DECK
    // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

    private func padTelemetryDeck(workspaceWidth: CGFloat) -> some View {
        let isCompact = workspaceWidth < 660
        let columns: [GridItem] = isCompact
            ? [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
            : [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]

        return LazyVGrid(columns: columns, spacing: 12) {
            padMetricCard(titleKey: "user_menu_stat_orders", count: state.activeOrdersCount, icon: "bag.fill", tint: Color.ppPrimary) {
                onAction(.orders)
            }
            padMetricCard(titleKey: "user_menu_stat_cart", count: state.cartCount, icon: "cart.fill", tint: Color.ppSuccess) {
                onAction(.cart)
            }
            padMetricCard(titleKey: "user_menu_stat_favorites", count: state.favoritesCount, icon: "star.fill", tint: Color.ppWarning) {
                onAction(.favorites)
            }
            padMetricCard(titleKey: "user_menu_stat_ads", count: state.myAdsCount, icon: "circle.hexagonpath.fill", tint: Color.purple) {
                onAction(.myAds)
            }
        }
    }

    private func padMetricCard(titleKey: String, count: Int, icon: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        }) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    ZStack {
                        Circle()
                            .fill(tint.opacity(0.12))
                            .frame(width: 36, height: 36)
                        Image(systemName: icon)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(tint)
                    }
                    Spacer()
                    Image(systemName: state.isArabic ? "chevron.left" : "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(Color.ppTextTertiary)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("\(count)")
                        .font(PPUserMenuFont.bold(size: 24, relativeTo: .title2))
                        .foregroundColor(Color.ppTextPrimary)

                    Text(loc(titleKey))
                        .font(PPUserMenuFont.medium(size: 12.5, relativeTo: .footnote))
                        .foregroundColor(Color.ppTextSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color.ppSurfaceElevated)
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(Color.ppSurfaceBorder, lineWidth: 0.8)
                    )
                    .shadow(color: Color.black.opacity(0.04), radius: 10, x: 0, y: 4)
            )
        }
        .buttonStyle(PPMenuCardButtonStyle())
        .hoverEffect(.lift)
    }

    // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    // MARK: - LIVE ORDER TRACKER COMMAND UNIT
    // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

    private func padOrderTrackerSection(workspaceWidth: CGFloat) -> some View {
        let isWideTracker = workspaceWidth >= 660

        return ZStack {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color.ppSurfaceElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .strokeBorder(Color.ppSurfaceBorder, lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(0.04), radius: 12, x: 0, y: 4)

            VStack(alignment: .leading, spacing: 16) {
                // Header Bar of Order Tracker
                HStack {
                    HStack(spacing: 8) {
                        Image(systemName: "clock.arrow.2.circlepath")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(Color.ppPrimary)

                        Text(loc("user_menu_order_tracker_title"))
                            .font(PPUserMenuFont.bold(size: 17, relativeTo: .headline))
                            .foregroundColor(Color.ppTextPrimary)
                    }

                    Spacer()

                    Button(action: {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        onAction(.orders)
                    }) {
                        HStack(spacing: 4) {
                            Text(loc("user_menu_orders_subtitle"))
                                .font(PPUserMenuFont.medium(size: 12.5, relativeTo: .footnote))
                                .foregroundColor(Color.ppPrimary)
                            Image(systemName: state.isArabic ? "chevron.left" : "chevron.right")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(Color.ppPrimary)
                        }
                    }
                }

                if state.hasActiveInFlightOrder {
                    if isWideTracker {
                        // Wide Screen: Full 5-milestone timeline
                        HStack(spacing: 0) {
                            stepperNode(titleKey: "user_menu_order_step_placed", step: 0, current: state.recentOrderStep)
                            stepperConnector(step: 0, current: state.recentOrderStep)
                            stepperNode(titleKey: "user_menu_order_step_confirmed", step: 1, current: state.recentOrderStep)
                            stepperConnector(step: 1, current: state.recentOrderStep)
                            stepperNode(titleKey: "user_menu_order_step_preparing", step: 2, current: state.recentOrderStep)
                            stepperConnector(step: 2, current: state.recentOrderStep)
                            stepperNode(titleKey: "user_menu_order_step_in_transit", step: 3, current: state.recentOrderStep)
                            stepperConnector(step: 3, current: state.recentOrderStep)
                            stepperNode(titleKey: "user_menu_order_step_delivered", step: 4, current: state.recentOrderStep)
                        }
                    } else {
                        // Compact iPad Portrait: Spatial Journey Card (Zero Text Clipping)
                        VStack(spacing: 12) {
                            // Active Milestone Callout Container
                            let stepInfo = orderStepDescription(step: state.recentOrderStep)
                            HStack(spacing: 12) {
                                ZStack {
                                    Circle()
                                        .fill(Color.ppPrimary.opacity(0.12))
                                        .frame(width: 44, height: 44)
                                    Image(systemName: stepInfo.icon)
                                        .font(.system(size: 18, weight: .bold))
                                        .foregroundColor(Color.ppPrimary)
                                }

                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(stepInfo.headline)
                                            .font(PPUserMenuFont.bold(size: 14.5, relativeTo: .subheadline))
                                            .foregroundColor(Color.ppTextPrimary)
                                            .lineLimit(1)

                                        Circle()
                                            .fill(Color.ppSuccess)
                                            .frame(width: 6, height: 6)
                                    }

                                    Text(stepInfo.subtitle)
                                        .font(PPUserMenuFont.regular(size: 12, relativeTo: .footnote))
                                        .foregroundColor(Color.ppTextSecondary)
                                        .lineLimit(1)
                                }

                                Spacer(minLength: 0)
                            }
                            .padding(12)
                            .background(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(Color.ppSurfaceBase)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                                            .strokeBorder(Color.ppSurfaceBorder, lineWidth: 0.8)
                                    )
                            )

                            // Segmented 5-Stage Visual Progress Bar
                            HStack(spacing: 4) {
                                ForEach(0..<5) { index in
                                    Capsule()
                                        .fill(index <= state.recentOrderStep
                                              ? LinearGradient(colors: [Color.ppPrimary, Color.ppPressedAction], startPoint: .leading, endPoint: .trailing)
                                              : LinearGradient(colors: [Color.ppSurfaceBorder, Color.ppSurfaceBorder], startPoint: .leading, endPoint: .trailing))
                                        .frame(height: 5)
                                }
                            }
                        }
                    }
                } else {
                    HStack {
                        Text(loc("user_menu_order_tracker_empty"))
                            .font(PPUserMenuFont.regular(size: 13, relativeTo: .footnote))
                            .foregroundColor(Color.ppTextSecondary)
                        Spacer()
                    }
                }
            }
            .padding(18)
        }
    }

    private func orderStepDescription(step: Int) -> (headline: String, subtitle: String, icon: String) {
        switch step {
        case 0:
            return (
                headline: loc("user_menu_order_step_placed"),
                subtitle: state.isArabic ? "تم استلام طلبك وبانتظار تأكيد المتجر" : "Order received, awaiting confirmation",
                icon: "doc.plaintext.fill"
            )
        case 1:
            return (
                headline: loc("user_menu_order_step_confirmed"),
                subtitle: state.isArabic ? "تم تأكيد طلبك والبدء في التحضير" : "Order confirmed, preparing items",
                icon: "checkmark.seal.fill"
            )
        case 2:
            return (
                headline: loc("user_menu_order_step_preparing"),
                subtitle: state.isArabic ? "جاري تجهيز وتغليف طلبك بعناية" : "Carefully packing your items",
                icon: "shippingbox.fill"
            )
        case 3:
            return (
                headline: loc("user_menu_order_step_in_transit"),
                subtitle: state.isArabic ? "مندوب التوصيل في طريقه إلى موقعك" : "Courier is on the way to you",
                icon: "box.truck.fill"
            )
        case 4:
            return (
                headline: loc("user_menu_order_step_delivered"),
                subtitle: state.isArabic ? "تم التوصيل بنجاح، نتمنى لك تجربة سعيدة" : "Delivered successfully, enjoy!",
                icon: "house.fill"
            )
        default:
            return (
                headline: loc("user_menu_order_tracker_title"),
                subtitle: loc("user_menu_orders_subtitle"),
                icon: "bag.fill"
            )
        }
    }

    private func stepperNode(titleKey: String, step: Int, current: Int) -> some View {
        let isDone = step <= current
        let isCurrent = step == current
        return VStack(spacing: 6) {
            ZStack {
                Circle()
                    .fill(isDone ? Color.ppPrimary : Color.ppSurfaceBase)
                    .frame(width: 22, height: 22)
                    .overlay(Circle().stroke(isCurrent ? Color.ppPrimary.opacity(0.35) : Color.clear, lineWidth: 4))

                if isDone {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white)
                }
            }

            Text(loc(titleKey))
                .font(PPUserMenuFont.medium(size: 11, relativeTo: .caption2))
                .foregroundColor(isDone ? Color.ppTextPrimary : Color.ppTextTertiary)
                .lineLimit(1)
        }
    }

    private func stepperConnector(step: Int, current: Int) -> some View {
        Rectangle()
            .fill(step < current ? Color.ppPrimary : Color.ppSurfaceBorder)
            .frame(height: 2)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 18)
    }

    // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    // MARK: - ACTIVITY & COMMERCE SERVICES DECK
    // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

    private func padActivityDeck(workspaceWidth: CGFloat) -> some View {
        let isSingleColumn = workspaceWidth < 640
        let columns: [GridItem] = isSingleColumn
            ? [GridItem(.flexible(), spacing: 12)]
            : [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]

        return VStack(alignment: .leading, spacing: 14) {
            Text(loc("user_menu_activity_section"))
                .font(PPUserMenuFont.bold(size: 18, relativeTo: .headline))
                .foregroundColor(Color.ppTextPrimary)

            LazyVGrid(columns: columns, spacing: 12) {
                padActivityTile(
                    icon: "cart.fill",
                    titleKey: "Cart",
                    subtitleKey: "user_menu_cart_subtitle",
                    tint: Color.ppSuccess,
                    count: state.cartCount
                ) {
                    onAction(.cart)
                }

                padActivityTile(
                    icon: "bag.fill",
                    titleKey: "OrderHistory",
                    subtitleKey: "user_menu_orders_subtitle",
                    tint: Color.ppPrimary,
                    count: state.activeOrdersCount
                ) {
                    onAction(.orders)
                }

                padActivityTile(
                    icon: "star.fill",
                    titleKey: "showfav",
                    subtitleKey: "user_menu_favorites_subtitle",
                    tint: Color.ppWarning,
                    count: state.favoritesCount
                ) {
                    onAction(.favorites)
                }

                padActivityTile(
                    icon: "circle.hexagonpath.fill",
                    titleKey: "myadsTitle",
                    subtitleKey: "user_menu_ads_subtitle",
                    tint: Color.purple,
                    count: state.myAdsCount
                ) {
                    onAction(.myAds)
                }

                padActivityTile(
                    icon: "bag.badge.plus",
                    titleKey: "purchased_profile_menu_title",
                    subtitleKey: "user_menu_purchased_subtitle",
                    tint: Color.ppInfo
                ) {
                    onAction(.purchased)
                }

                if state.isProductionActive {
                    padActivityTile(
                        icon: "doc.on.doc.fill",
                        titleKey: "showProdection",
                        subtitleKey: "user_menu_production_subtitle",
                        tint: Color.orange
                    ) {
                        onAction(.production)
                    }
                }
            }
        }
    }

    private func padActivityTile(icon: String, titleKey: String, subtitleKey: String, tint: Color, count: Int = 0, action: @escaping () -> Void) -> some View {
        Button(action: {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        }) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .fill(tint.opacity(0.12))
                        .frame(width: 48, height: 48)
                    Image(systemName: icon)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(tint)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(loc(titleKey))
                        .font(PPUserMenuFont.bold(size: 16.5, relativeTo: .headline))
                        .foregroundColor(Color.ppTextPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)

                    Text(loc(subtitleKey))
                        .font(PPUserMenuFont.regular(size: 12.5, relativeTo: .footnote))
                        .foregroundColor(Color.ppTextSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }

                Spacer(minLength: 8)

                if count > 0 {
                    Text("\(count)")
                        .font(PPUserMenuFont.bold(size: 12.5, relativeTo: .caption))
                        .foregroundColor(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3.5)
                        .background(Capsule().fill(tint))
                }

                Image(systemName: state.isArabic ? "chevron.left" : "chevron.right")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(Color.ppTextTertiary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color.ppSurfaceElevated)
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(Color.ppSurfaceBorder, lineWidth: 0.8)
                    )
                    .shadow(color: Color.black.opacity(0.035), radius: 10, x: 0, y: 4)
            )
        }
        .buttonStyle(PPMenuCardButtonStyle())
        .hoverEffect(.lift)
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - 8. ROOT ADAPTIVE SCREEN CONTAINER
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

public struct PPUserMenuRootView: View {
    @ObservedObject public var state: PPUserMenuState
    public let onAction: (PPUserMenuActionType) -> Void

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    public init(state: PPUserMenuState, onAction: @escaping (PPUserMenuActionType) -> Void) {
        self.state = state
        self.onAction = onAction
    }

    public var body: some View {
        Group {
            if UIDevice.current.userInterfaceIdiom == .pad && horizontalSizeClass == .regular {
                PPUserMenuPadView(state: state, onAction: onAction)
            } else {
                PPUserMenuPhoneView(state: state, onAction: onAction)
            }
        }
        .id(state.languageCode)
        .environment(\.layoutDirection, state.isArabic ? .rightToLeft : .leftToRight)
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - 9. UIKIT HOSTING CONTROLLER BRIDGE
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

@objc(PPUserMenuHostingController)
public final class PPUserMenuHostingController: UIViewController {
    @objc public weak var delegate: PPUserMenuHostingDelegate?
    public let state = PPUserMenuState()
    private var hostingController: UIHostingController<PPUserMenuRootView>?

    @objc public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear

        let rootView = PPUserMenuRootView(state: state) { [weak self] action in
            self?.delegate?.userMenuDidSelectAction(action)
        }

        let hosting = UIHostingController(rootView: rootView)
        hosting.view.backgroundColor = .clear
        hosting.view.translatesAutoresizingMaskIntoConstraints = false

        addChild(hosting)
        view.addSubview(hosting.view)
        NSLayoutConstraint.activate([
            hosting.view.topAnchor.constraint(equalTo: view.topAnchor),
            hosting.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hosting.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hosting.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        hosting.didMove(toParent: self)
        self.hostingController = hosting

        registerLanguageNotifications()
        refreshState()
    }

    private func registerLanguageNotifications() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleLanguageDidChange),
            name: NSNotification.Name("LanguageDidChangeNotification"),
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleLanguageDidChange),
            name: NSNotification.Name("PPLanguageDidChangeNotification"),
            object: nil
        )
    }

    @objc private func handleLanguageDidChange() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.refreshState()
            self.view.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage()
        }
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    @objc public func refreshState() {
        // Sync with UserManager
        let user = UserManager.shared().currentUser
        let loggedIn = (user != nil)
        state.isLoggedIn = loggedIn

        if let user = user {
            let bestName = user.ppBestDisplayName()
            state.displayName = !bestName.isEmpty ? bestName : "PurePets"
            state.avatarURL = user.userImageUrl
            let email = user.userEmail
            state.metaInfo = !email.isEmpty ? email : (user.mobileNo ?? "")
            state.isProductionActive = (user.prodectionStatus.lowercased() == "active")
        } else {
            state.displayName = "PurePets"
            state.avatarURL = nil
            state.metaInfo = ""
            state.isProductionActive = false
        }

        // Cart Count
        state.cartCount = PPHomeDataBridge.currentCartItemCount()

        // Appearance Mode
        let currentTheme = PPThemeManager.shared().loadUserInterfaceStyle()
        let visualStyle = traitCollection.userInterfaceStyle
        let isDark = (visualStyle == .dark)

        if isDark {
            state.appearanceTitleKey = "LightMode"
            state.appearanceIcon = "sun.max.fill"
            state.appearanceTint = .yellow
        } else if currentTheme == .light {
            state.appearanceTitleKey = "SystemMode"
            state.appearanceIcon = "iphone"
            state.appearanceTint = .blue
        } else {
            state.appearanceTitleKey = "DarkMode"
            state.appearanceIcon = "moon.fill"
            state.appearanceTint = .indigo
        }

        // Shared Home + marketplace accent ownership.
        state.usesCategoryAccentColors = UserDefaults.standard.bool(
            forKey: "pp.marketplace.usesMainKindAccentColors"
        )

        // Language
        let isArabic = Language.isRTL()
        state.isArabic = isArabic
        state.languageCode = Language.currentLanguageCode() ?? (isArabic ? "ar" : "en")
        state.languageTitleKey = isArabic ? "English" : "Arabic"

        // Country
        if let code = CountryModel.safeCurrentCountryISOCode(), !code.isEmpty {
            state.countryCode = code.uppercased()
            state.countryFlag = (state.countryCode == "QA") ? "🇶🇦" : "📍"
        }
    }

    public override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        refreshState()
    }
}
