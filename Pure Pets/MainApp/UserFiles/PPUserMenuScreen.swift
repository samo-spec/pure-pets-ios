//
//  PPUserMenuScreen.swift
//  Pure Pets
//
//  Created for PurePets Category-Defining iOS & iPadOS Experience.
//

import SwiftUI
import UIKit
import FirebaseAuth
import UserNotifications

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
    case savedAddresses
    case pets
    case notificationsInbox
    case home
    case profileCountry
}

@objc public protocol PPUserMenuHostingDelegate: AnyObject {
    func userMenuDidSelectAction(_ action: PPUserMenuActionType)
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - 3. OBSERVABLE STATE MODEL
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

enum PPMenuCompletionField: String, CaseIterable {
    case username, firstName, lastName, phone, country, avatar

    var titleKey: String { "user_menu_completion_" + rawValue }
    var symbol: String {
        switch self {
        case .username: return "at"
        case .firstName, .lastName: return "person"
        case .phone: return "phone"
        case .country: return "globe"
        case .avatar: return "person.crop.circle"
        }
    }
}

// The same assessment drives the score and missing-field guidance.
struct PPMenuCompletionAssessment {
    let missing: [PPMenuCompletionField]

    init(username: String, firstName: String, lastName: String,
         phone: String, countryID: Int, avatarURL: URL?) {
        func clean(_ value: String) -> String {
            value.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let hasAvatar = avatarURL.map {
            ["http", "https"].contains($0.scheme?.lowercased() ?? "") &&
            !($0.host ?? "").isEmpty
        } ?? false
        let fields: [(PPMenuCompletionField, Bool)] = [
            (.username, clean(username).count >= 3),
            (.firstName, !clean(firstName).isEmpty),
            (.lastName, !clean(lastName).isEmpty),
            (.phone, !clean(phone).isEmpty),
            (.country, countryID > 0),
            (.avatar, hasAvatar)
        ]
        missing = fields.filter { !$0.1 }.map { $0.0 }
    }
}

public final class PPUserMenuState: ObservableObject {
    @Published public var isLoggedIn: Bool = false
    @Published public var displayName: String = ""
    @Published public var metaInfo: String = ""
    @Published public var profileHandle: String = ""
    @Published public var phoneNumber: String = ""
    @Published public var countryName: String = ""
    @Published var missingProfileFields: [PPMenuCompletionField] = PPMenuCompletionField.allCases
    public var profileCompletion: Int {
        guard isLoggedIn else { return 0 }
        let total = PPMenuCompletionField.allCases.count
        return Int((Double(total - missingProfileFields.count) / Double(total) * 100).rounded())
    }
    @Published public var isVerified: Bool = false
    @Published public var notificationBadgeCount: Int = 0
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

private extension Color {
    /// Keep the existing app palette, with a translucent card surface over its shared background.
    static var ppMenuCardSurface: Color {
        Color.ppSurfaceElevated.opacity(UIAccessibility.isReduceTransparencyEnabled ? 1 : 0.84)
    }
}

private enum PPMenuSurfaceTokens {
    // Shared legacy geometry remains unchanged for the iPad workbench and common components.
    static let card: CGFloat = 20
    static let hero: CGFloat = 24
    static let section: CGFloat = 20
    static let nested: CGFloat = 16
    static let action: CGFloat = 18
    static let option: CGFloat = 14
    static let icon: CGFloat = 12
    static let headerControl: CGFloat = 14
    static let horizontal: CGFloat = 20
    static let screenSpacing: CGFloat = 20
    static let sectionSpacing: CGFloat = 14
    static let cardPadding: CGFloat = 18
}

private enum PPMenuPhoneSurfaceTokens {
    // Phone-only geometry: compact and aligned to the shared app spacing/radius scale.
    static let card: CGFloat = PPCorner.card
    static let hero: CGFloat = PPCorner.card
    static let section: CGFloat = PPCorner.card
    static let nested: CGFloat = PPCorner.medium
    static let action: CGFloat = PPCorner.small
    static let option: CGFloat = PPCorner.small
    static let icon: CGFloat = PPCorner.verysmall
    static let headerControl: CGFloat = PPCorner.small
    static let horizontal: CGFloat = PPSpace.lg
    static let screenSpacing: CGFloat = PPSpace.base
    static let sectionSpacing: CGFloat = PPSpace.md
    static let cardPadding: CGFloat = PPSpace.base
}

private enum PPMenuIconMetrics {
    static let header: CGFloat = 19
    static let section: CGFloat = 20
    static let action: CGFloat = 29
    static let row: CGFloat = 18
    static let utility: CGFloat = 12
}

private enum PPMenuPhoneIconMetrics {
    static let header: CGFloat = 18
    static let section: CGFloat = 19
    static let action: CGFloat = 27
    static let row: CGFloat = 18
    static let utility: CGFloat = 11
}

private enum PPMenuTypographyMetrics {
    static let pageTitle: CGFloat = 30
    static let sectionTitle: CGFloat = 20
    static let identityTitle: CGFloat = 21
    static let rowTitle: CGFloat = 16
    static let body: CGFloat = 15
    static let supporting: CGFloat = 14
    static let caption: CGFloat = 13
}

private enum PPMenuPhoneTypographyMetrics {
    static let pageTitle: CGFloat = 29
    static let sectionTitle: CGFloat = 19
    static let identityTitle: CGFloat = 22
    static let rowTitle: CGFloat = 16
    static let body: CGFloat = 15
    static let supporting: CGFloat = 13.5
    static let caption: CGFloat = 12.5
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
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(tint)
                        .frame(width: 32, height: 32)
                        .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: PPMenuSurfaceTokens.icon, style: .continuous))
                        .accessibilityHidden(true)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.forward")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.ppTextSecondary)
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: subtitle)
                        .font(PPUserMenuFont.regular(size: PPMenuTypographyMetrics.caption, relativeTo: .caption))
                        .foregroundStyle(Color.ppTextSecondary)
                    Text(verbatim: title)
                        .font(PPUserMenuFont.bold(size: 16.5, relativeTo: .headline))
                        .foregroundStyle(Color.ppTextPrimary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 96, alignment: .leading)
            .background(Color.ppMenuCardSurface, in: RoundedRectangle(cornerRadius: PPMenuSurfaceTokens.card, style: .continuous))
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
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityValue(Text(verbatim: subtitle))
    }
}

/// One persisted accent choice shared by Home and marketplace surfaces.
/// The selector is intentionally brand-led; category mode is previewed as a
/// palette, while selected controls retain a stable Pure Pets interaction color.
struct PPMarketplaceAccentModeControl: View {
    let usesCategoryColors: Bool
    var phonePresentation = false
    let onSelect: (Bool) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if phonePresentation {
                phoneBody
            } else {
                regularBody
            }
        }
    }

    private var phoneBody: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(loc("user_menu_color_system_title"))
                        .font(PPUserMenuFont.bold(size: 18, relativeTo: .headline))
                        .foregroundStyle(Color.ppTextPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Text(loc("user_menu_color_system_scope"))
                        .font(PPUserMenuFont.regular(size: 13.5, relativeTo: .subheadline))
                        .foregroundStyle(Color.ppTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "paintpalette.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color.ppPrimary)
                    .frame(width: 38, height: 38)
                    .background(Color.ppPrimary.opacity(0.09), in: RoundedRectangle(cornerRadius: PPMenuPhoneSurfaceTokens.icon, style: .continuous))
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)

            Divider().accessibilityHidden(true)
            phoneOption(isCategory: false)
            Divider().padding(.leading, 16).accessibilityHidden(true)
            phoneOption(isCategory: true)

            HStack(alignment: .top, spacing: 7) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.ppPrimary)
                    .padding(.top, 1)
                    .accessibilityHidden(true)
                Text(loc("user_menu_color_system_saved"))
                    .font(PPUserMenuFont.regular(size: PPMenuPhoneTypographyMetrics.caption, relativeTo: .footnote))
                    .foregroundStyle(Color.ppTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 16)
            .padding(.top, 7)
            .padding(.bottom, 14)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.ppMenuCardSurface, in: RoundedRectangle(cornerRadius: PPMenuPhoneSurfaceTokens.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: PPMenuPhoneSurfaceTokens.card, style: .continuous)
                .strokeBorder(
                    Color.ppSurfaceBorder.opacity(contrast == .increased ? 1 : 0.78),
                    lineWidth: contrast == .increased ? 1 : 0.8
                )
                .allowsHitTesting(false)
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: usesCategoryColors)
        .accessibilityElement(children: .contain)
    }

    private func phoneOption(isCategory: Bool) -> some View {
        let selected = usesCategoryColors == isCategory
        let titleKey = isCategory ? "settings_marketplace_accent_main_kind" : "settings_marketplace_accent_brand"
        let detailKey = isCategory ? "settings_marketplace_accent_main_kind_desc" : "settings_marketplace_accent_brand_desc"
        return Button {
            guard !selected else { return }
            onSelect(isCategory)
        } label: {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(loc(titleKey))
                        .font(PPUserMenuFont.bold(size: 15.5, relativeTo: .body))
                        .foregroundStyle(Color.ppTextPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(loc(detailKey))
                        .font(PPUserMenuFont.regular(size: 13, relativeTo: .footnote))
                        .foregroundStyle(Color.ppTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Group {
                    if isCategory {
                        phoneCategorySwatches
                    } else {
                        Circle()
                            .fill(Color.ppPrimary)
                            .frame(width: 14, height: 14)
                    }
                }
                .frame(width: 40, height: 40)
                .background(
                    (isCategory ? Color.ppInfo : Color.ppPrimary).opacity(0.08),
                    in: RoundedRectangle(cornerRadius: PPMenuPhoneSurfaceTokens.icon, style: .continuous)
                )
                .accessibilityHidden(true)

                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(selected ? Color.ppPrimary : Color.ppTextSecondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(minHeight: 68)
            .background(
                selected ? Color.ppPrimary.opacity(0.055) : Color.clear,
                in: RoundedRectangle(cornerRadius: PPMenuPhoneSurfaceTokens.option, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: PPMenuPhoneSurfaceTokens.option, style: .continuous)
                    .strokeBorder(
                        selected ? Color.ppPrimary.opacity(0.42) : Color.clear,
                        lineWidth: selected ? 1 : 0
                    )
                    .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(loc(titleKey))
        .accessibilityValue(selected ? loc("user_menu_color_system_selected") : loc("user_menu_color_system_not_selected"))
        .accessibilityHint(loc("user_menu_color_system_hint"))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var phoneCategorySwatches: some View {
        HStack(spacing: 3) {
            Circle().fill(Color.ppSoftRose)
            Circle().fill(Color.ppQuickActionServices)
            Circle().fill(Color.ppMineralBeige)
            Circle().fill(Color.ppInfo)
        }
        .frame(width: 32, height: 10)
        .accessibilityHidden(true)
    }

    private var regularBody: some View {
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
        .background(Color.ppMenuCardSurface, in: RoundedRectangle(cornerRadius: PPMenuSurfaceTokens.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: PPMenuSurfaceTokens.card, style: .continuous)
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
                in: RoundedRectangle(cornerRadius: PPMenuSurfaceTokens.option, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: PPMenuSurfaceTokens.option, style: .continuous)
                    .strokeBorder(
                        selected ? Color.ppPrimary.opacity(0.52) : Color.ppSurfaceBorder,
                        lineWidth: selected ? 1.35 : 0.8
                    )
                    .allowsHitTesting(false)
            }
            .contentShape(RoundedRectangle(cornerRadius: PPMenuSurfaceTokens.option, style: .continuous))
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
    var phonePresentation = false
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
                    RoundedRectangle(cornerRadius: phonePresentation ? PPMenuPhoneSurfaceTokens.icon : PPMenuSurfaceTokens.icon, style: .continuous)
                        .fill(phonePresentation ? tint.opacity(isDestructive ? 0.10 : 0.085) : tint.opacity(isDestructive ? 0.12 : 0.13))
                        .frame(width: phonePresentation ? 34 : 36, height: phonePresentation ? 34 : 36)

                    Image(systemName: icon)
                        .font(.system(size: phonePresentation ? 17 : PPMenuIconMetrics.row, weight: .medium))
                        .foregroundStyle(tint)
                }

                // Title & Subtitle Stack
                VStack(alignment: .leading, spacing: 3) {
                    Text(loc(titleKey))
                        .font(PPUserMenuFont.bold(size: phonePresentation ? 16.5 : 16, relativeTo: .headline))
                        .foregroundColor(isDestructive ? Color.ppError : Color.ppTextPrimary)
                        .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                        .minimumScaleFactor(phonePresentation ? 1 : 0.85)

                    Text(loc(subtitleKey))
                        .font(PPUserMenuFont.regular(size: phonePresentation ? 13.5 : 12.5, relativeTo: .footnote))
                        .foregroundColor(isDestructive ? Color.ppError.opacity(0.7) : Color.ppTextSecondary)
                        .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                        .minimumScaleFactor(phonePresentation ? 1 : 0.85)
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
            .padding(.horizontal, phonePresentation ? 14 : 16)
            .padding(.vertical, phonePresentation ? 10 : 12)
            .frame(minHeight: phonePresentation ? 64 : 56)
            .background {
                if !grouped {
                    RoundedRectangle(cornerRadius: phonePresentation ? PPMenuPhoneSurfaceTokens.card : PPMenuSurfaceTokens.card, style: .continuous)
                        .fill(Color.ppMenuCardSurface)
                        .overlay {
                            if contrast == .increased {
                                RoundedRectangle(cornerRadius: phonePresentation ? PPMenuPhoneSurfaceTokens.card : PPMenuSurfaceTokens.card, style: .continuous)
                                    .strokeBorder(Color.ppTextSecondary, lineWidth: 1)
                            }
                        }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PPMenuCardButtonStyle(scaleAmount: phonePresentation ? 0.99 : 0.975))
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
        Button {
            onAction(state.isLoggedIn ? .profile : .login)
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                if typeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 12) {
                        portrait
                        identity
                    }
                } else {
                    HStack(alignment: .center, spacing: 14) {
                        portrait
                        identity
                        Image(systemName: "chevron.forward")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Color.ppTextSecondary)
                            .accessibilityHidden(true)
                    }
                }
                HStack(spacing: 7) {
                    Image(systemName: state.isLoggedIn ? "square.and.pencil" : "person.crop.circle.badge.plus")
                        .font(.system(size: 15, weight: .medium))
                        .accessibilityHidden(true)
                    Text(loc(state.isLoggedIn ? "user_menu_profile_action" : "user_menu_login_action"))
                        .font(PPUserMenuFont.bold(size: 17, relativeTo: .body))
                }
                .foregroundStyle(Color.ppPrimary)
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: PPMenuSurfaceTokens.card, style: .continuous)
                    .fill(Color.ppMenuCardSurface)
            }
            .overlay {
                RoundedRectangle(cornerRadius: PPMenuSurfaceTokens.card, style: .continuous)
                    .strokeBorder(contrast == .increased ? Color.ppTextSecondary : Color.ppSurfaceBorder, lineWidth: 1)
                    .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PPMenuCardButtonStyle(scaleAmount: 0.99))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accountTitle)
        .accessibilityValue(detail)
        .accessibilityHint(loc("profile_overview_open_hint"))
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
        .frame(width: 68, height: 68)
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
                .font(PPUserMenuFont.bold(size: 27, relativeTo: .title2))
                .foregroundStyle(Color.ppTextPrimary)
                .accessibilityAddTraits(.isHeader)

            Text(verbatim: detail)
                .font(PPUserMenuFont.regular(size: 15, relativeTo: .subheadline))
                .foregroundStyle(Color.ppTextSecondary)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

}

private struct PPUserMenuPreferenceRow: View {
    let icon: String
    let title: String
    let value: String
    let tint: Color
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: action) {
            HStack(spacing: 11) {
                Image(systemName: icon)
                    .font(.system(size: PPMenuPhoneIconMetrics.row, weight: .medium))
                    .foregroundStyle(tint)
                    .frame(width: 34, height: 34)
                    .background(tint.opacity(0.09), in: RoundedRectangle(cornerRadius: PPMenuPhoneSurfaceTokens.icon, style: .continuous))
                    .accessibilityHidden(true)
                if typeSize >= .xxLarge {
                    VStack(alignment: .leading, spacing: 4) {
                        titleText
                        valueText
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    titleText
                    Spacer(minLength: 8)
                    valueText
                        .multilineTextAlignment(.trailing)
                }
                Image(systemName: "chevron.forward")
                    .font(.system(size: PPMenuPhoneIconMetrics.utility, weight: .medium))
                    .foregroundStyle(Color.ppTextSecondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(minHeight: 60)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(value)
    }

    private var titleText: some View {
        Text(verbatim: title)
            .font(PPUserMenuFont.medium(size: 16, relativeTo: .body))
            .foregroundStyle(Color.ppTextPrimary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var valueText: some View {
        Text(verbatim: value)
            .font(PPUserMenuFont.regular(size: 14, relativeTo: .subheadline))
            .foregroundStyle(Color.ppTextSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}


private struct PPProfileOverviewAvatar: View {
    let url: URL?
    let displayName: String
    let isLoggedIn: Bool
    let action: () -> Void

    private var initials: String {
        let parts = displayName.split(whereSeparator: \.isWhitespace)
        return parts.prefix(2).compactMap(\.first).map(String.init).joined()
    }

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(Color.ppPrimary.opacity(0.08))

                Group {
                    if let url, isLoggedIn {
                        AsyncImage(url: url) { phase in
                            if case .success(let image) = phase {
                                image.resizable().scaledToFill()
                            } else {
                                fallback
                            }
                        }
                    } else {
                        fallback
                    }
                }
                .frame(width: 76, height: 76)
                .clipShape(Circle())

                Circle()
                    .strokeBorder(Color.ppPrimary.opacity(0.22), lineWidth: 2)
                    .frame(width: 82, height: 82)
            }
            .frame(width: 84, height: 84)
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: "camera.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.ppPrimary)
                    .frame(width: 30, height: 30)
                    .background(Color.ppSurfaceElevated, in: Circle())
                    .overlay(Circle().strokeBorder(Color.ppSurfaceBorder, lineWidth: 1))
                    .padding(1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PPMenuCardButtonStyle(scaleAmount: 0.985))
        .accessibilityLabel(loc("profile_overview_avatar_action"))
        .accessibilityHint(loc("profile_overview_open_hint"))
    }

    @ViewBuilder
    private var fallback: some View {
        ZStack {
            Circle().fill(Color.ppPrimary.opacity(0.10))
            Text(initials.isEmpty ? "PP" : initials.uppercased())
                .font(PPUserMenuFont.bold(size: 30, relativeTo: .title2))
                .foregroundStyle(Color.ppTextPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
        }
    }
}

private struct PPProfileOverviewActionTile: View {
    let symbol: String
    let title: String
    let tint: Color
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorSchemeContrast) private var contrast

    private var icon: some View {
        Image(systemName: symbol)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: 30, height: 30)
            .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: PPMenuPhoneSurfaceTokens.icon, style: .continuous))
            .accessibilityHidden(true)
    }

    private var label: some View {
        Text(verbatim: title)
            .font(PPUserMenuFont.bold(size: 14, relativeTo: .subheadline))
            .foregroundStyle(Color.ppTextPrimary)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    var body: some View {
        Button(action: action) {
            Group {
                if typeSize >= .xxLarge {
                    HStack(spacing: 10) {
                        icon
                        label
                        Image(systemName: "chevron.forward")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(tint)
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                } else {
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(spacing: 6) {
                            icon
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.forward")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(tint.opacity(0.9))
                                .accessibilityHidden(true)
                        }
                        label
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
            .background(Color.ppMenuCardSurface, in: RoundedRectangle(cornerRadius: PPMenuPhoneSurfaceTokens.action, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: PPMenuPhoneSurfaceTokens.action, style: .continuous)
                    .strokeBorder(
                        tint.opacity(contrast == .increased ? 0.8 : 0.20),
                        lineWidth: contrast == .increased ? 1.5 : 0.8
                    )
                    .allowsHitTesting(false)
            }
            .contentShape(RoundedRectangle(cornerRadius: PPMenuPhoneSurfaceTokens.action, style: .continuous))
        }
        .buttonStyle(PPMenuCardButtonStyle(scaleAmount: 0.99))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityHint(loc("profile_overview_open_hint"))
    }
}

private struct PPProfileOverviewInfoRow: View {
    let symbol: String
    let title: String
    let value: String
    var forceLeftToRight = false
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.layoutDirection) private var layoutDirection

    private var iconAndTitle: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: PPMenuPhoneIconMetrics.row, weight: .medium))
                .foregroundStyle(Color.ppTextSecondary)
                .frame(width: 20)
                .accessibilityHidden(true)

            Text(verbatim: title)
                .font(PPUserMenuFont.medium(size: 14.5, relativeTo: .body))
                .foregroundStyle(Color.ppTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var valueText: some View {
        Text(verbatim: value.isEmpty ? loc("profile_overview_missing_value") : value)
            .font(PPUserMenuFont.bold(size: 15.5, relativeTo: .body))
            .foregroundStyle(Color.ppTextPrimary)
            .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
            .minimumScaleFactor(0.86)
            .multilineTextAlignment(.trailing)
            .environment(\.layoutDirection, forceLeftToRight ? .leftToRight : layoutDirection)
    }

    var body: some View {
        Button(action: action) {
            Group {
                if typeSize.isAccessibilitySize || typeSize >= .xxLarge {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 10) {
                            iconAndTitle
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.forward")
                                .font(.system(size: PPMenuPhoneIconMetrics.utility, weight: .medium))
                                .foregroundStyle(Color.ppTextSecondary)
                                .accessibilityHidden(true)
                        }
                        valueText
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else {
                    HStack(spacing: 10) {
                        iconAndTitle
                        Spacer(minLength: 8)
                        valueText
                            .frame(maxWidth: .infinity, alignment: .trailing)
                        Image(systemName: "chevron.forward")
                            .font(.system(size: PPMenuPhoneIconMetrics.utility, weight: .medium))
                            .foregroundStyle(Color.ppTextSecondary)
                            .accessibilityHidden(true)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(minHeight: 60)
            .contentShape(Rectangle())
        }
        .buttonStyle(PPMenuCardButtonStyle(scaleAmount: 0.995))
        .accessibilityLabel(title)
        .accessibilityValue(value.isEmpty ? loc("profile_overview_missing_value") : value)
        .accessibilityHint(loc("profile_overview_open_hint"))
    }
}

private struct PPProfileOverviewPreferenceRow: View {
    let symbol: String
    let title: String
    let subtitle: String
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    private var iconView: some View {
        Image(systemName: symbol)
            .font(.system(size: 18, weight: .medium))
            .foregroundStyle(Color.ppPrimary)
            .frame(width: 36, height: 36)
            .background(Color.ppPrimary.opacity(0.09), in: RoundedRectangle(cornerRadius: PPMenuPhoneSurfaceTokens.icon, style: .continuous))
            .accessibilityHidden(true)
    }

    private var copyView: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(verbatim: title)
                .font(PPUserMenuFont.bold(size: 15.5, relativeTo: .body))
                .foregroundStyle(Color.ppTextPrimary)
                .fixedSize(horizontal: false, vertical: true)

            Text(verbatim: subtitle)
                .font(PPUserMenuFont.regular(size: 13, relativeTo: .subheadline))
                .foregroundStyle(Color.ppTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    var body: some View {
        Button(action: action) {
            Group {
                if typeSize >= .xxLarge {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 10) {
                            iconView
                            copyView
                        }
                        Image(systemName: "chevron.forward")
                            .font(.system(size: PPMenuPhoneIconMetrics.utility, weight: .medium))
                            .foregroundStyle(Color.ppTextSecondary)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                } else {
                    HStack(spacing: 11) {
                        iconView
                        copyView
                        Image(systemName: "chevron.forward")
                            .font(.system(size: PPMenuPhoneIconMetrics.utility, weight: .medium))
                            .foregroundStyle(Color.ppTextSecondary)
                            .accessibilityHidden(true)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(minHeight: 64)
            .contentShape(Rectangle())
        }
        .buttonStyle(PPMenuCardButtonStyle(scaleAmount: 0.99))
        .accessibilityElement(children: .combine)
        .accessibilityHint(loc("profile_overview_open_hint"))
    }
}

private struct PPProfileOverviewProgressBar: View {
    let value: Int

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.ppPrimary.opacity(0.14))
                Capsule()
                    .fill(Color.ppPrimary)
                    .frame(width: geometry.size.width * CGFloat(min(max(value, 0), 100)) / 100)
            }
        }
        .frame(height: 8)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement()
        .accessibilityLabel(loc("profile_overview_profile_completion"))
        .accessibilityValue("\(value)%")
    }
}

private struct PPMenuCompletionChecklist: View {
    let fields: [PPMenuCompletionField]
    var showsAction = true
    let onEdit: () -> Void

    var body: some View {
        if fields.isEmpty {
            Label(loc("user_menu_completion_done"), systemImage: "checkmark.seal.fill")
                .font(PPUserMenuFont.medium(size: 14))
                .foregroundStyle(Color.ppSuccess)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Text(loc("user_menu_completion_missing_title"))
                    .font(PPUserMenuFont.bold(size: 15))
                    .foregroundStyle(Color.ppTextPrimary)
                    .accessibilityAddTraits(.isHeader)

                ForEach(fields, id: \.rawValue) { field in
                    HStack(spacing: 10) {
                        Image(systemName: field.symbol)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(Color.ppPrimary)
                            .frame(width: 26, height: 26)
                            .accessibilityHidden(true)
                        Text(loc(field.titleKey))
                            .font(PPUserMenuFont.medium(size: 15))
                            .foregroundStyle(Color.ppTextPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 4)
                        Image(systemName: "circle")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Color.ppTextSecondary)
                            .accessibilityHidden(true)
                    }
                    .accessibilityElement(children: .combine)
                }

                if showsAction {
                    Button(action: onEdit) {
                        HStack(spacing: 8) {
                            Text(loc("user_menu_completion_action"))
                                .font(PPUserMenuFont.bold(size: 15))
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 4)
                            Image(systemName: "chevron.forward")
                                .font(.system(size: 13, weight: .semibold))
                                .accessibilityHidden(true)
                        }
                        .foregroundStyle(Color.ppPrimary)
                        .frame(minHeight: 44)
                        .padding(.horizontal, 12)
                        .background(Color.ppPrimary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(PPMenuCardButtonStyle(scaleAmount: 0.99))
                }
            }
            .padding(12)
            .background(Color.ppSurface.opacity(0.48), in: RoundedRectangle(cornerRadius: 14))
        }
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - 6B. ACCOUNT HUB PRESENTATION
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

private struct PPMenuActivityTile: View {
    let icon: String
    let titleKey: String
    let subtitleKey: String
    let tint: Color
    var badgeCount: Int = 0
    let action: () -> Void

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 8) {
                    Image(systemName: icon)
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(tint)
                        .frame(width: 38, height: 38)
                        .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: PPMenuPhoneSurfaceTokens.icon, style: .continuous))
                        .accessibilityHidden(true)

                    Spacer(minLength: 0)

                    if badgeCount > 0 {
                        Text("\(badgeCount)")
                            .font(PPUserMenuFont.bold(size: 12, relativeTo: .caption))
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(tint))
                            .accessibilityHidden(true)
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(loc(titleKey))
                        .font(PPUserMenuFont.bold(size: 16, relativeTo: .headline))
                        .foregroundStyle(Color.ppTextPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(loc(subtitleKey))
                        .font(PPUserMenuFont.regular(size: 12.5, relativeTo: .caption))
                        .foregroundStyle(Color.ppTextSecondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }
            .padding(13)
            .frame(maxWidth: .infinity, minHeight: 112, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(PPMenuCardButtonStyle(scaleAmount: 0.99))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(loc(titleKey)), \(loc(subtitleKey))")
        .accessibilityValue(badgeCount > 0 ? String(badgeCount) : "")
        .accessibilityHint(loc("profile_overview_open_hint"))
    }
}

struct PPUserMenuPhoneView: View {
    @ObservedObject var state: PPUserMenuState
    let onAction: (PPUserMenuActionType) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.layoutDirection) private var layoutDirection

    // Temporary presentation switch: set to false to restore the separate personal-information summary.
    private static let temporarilyHidesPersonalInformationSection = true

    private var usesStackedLayout: Bool {
        typeSize >= .xxLarge
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: usesStackedLayout ? 18 : PPMenuPhoneSurfaceTokens.screenSpacing) {
                profileHeaderBar

                if state.isOffline {
                    offlineStatusBanner
                }

                heroProfileVitrine

                if state.isLoggedIn && !Self.temporarilyHidesPersonalInformationSection {
                    accountSummarySection
                }

                activitySection
                quickAccessMatrix
                toolsSection
            }
            .padding(.top, 8)
            .padding(.bottom, 140)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .background(Color.clear)
    }

    private var offlineStatusBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "wifi.slash")
                .font(.system(size: 13, weight: .semibold))
                .accessibilityHidden(true)

            Text(loc("user_menu_offline_pill"))
                .font(PPUserMenuFont.medium(size: 12.5, relativeTo: .caption))

            Spacer(minLength: 8)

            Button {
                onAction(.profile)
            } label: {
                Text(loc("user_menu_retry_action"))
                    .font(PPUserMenuFont.bold(size: 14, relativeTo: .footnote))
                    .underline()
                    .frame(minHeight: 44)
            }
            .buttonStyle(PPMenuCardButtonStyle(scaleAmount: 0.99))
        }
        .foregroundStyle(Color.ppWarning)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Capsule().fill(Color.ppWarning.opacity(0.12)))
        .padding(.horizontal, PPMenuPhoneSurfaceTokens.horizontal)
    }

    private var profileHeaderBar: some View {
        HStack(alignment: .center, spacing: 16) {
            profileTitleBlock
                .layoutPriority(1)

            profileHeaderButton(
                symbol: "bell",
                label: loc("profile_overview_notifications"),
                showsBadge: true
            ) {
                onAction(state.isLoggedIn ? .notificationsInbox : .login)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
        .padding(.horizontal, PPMenuPhoneSurfaceTokens.horizontal)
    }

    private func profileHeaderButton(
        symbol: String,
        label: String,
        showsBadge: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            ZStack {
                RoundedRectangle(cornerRadius: PPMenuPhoneSurfaceTokens.headerControl, style: .continuous)
                    .fill(Color.ppMenuCardSurface)

                Image(systemName: symbol)
                    .font(.system(size: PPMenuPhoneIconMetrics.header, weight: .semibold))
                    .foregroundStyle(Color.ppTextPrimary)
            }
            .frame(width: 46, height: 46)
            .overlay(alignment: .topTrailing) {
                if showsBadge && state.notificationBadgeCount > 0 {
                    Circle()
                        .fill(Color.ppPrimary)
                        .frame(width: 10, height: 10)
                        .overlay(Circle().stroke(Color.ppSurfaceElevated, lineWidth: 2))
                        .padding(3)
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: PPMenuPhoneSurfaceTokens.headerControl, style: .continuous)
                    .stroke(Color.ppSurfaceBorder.opacity(contrast == .increased ? 1 : 0.76), lineWidth: 1)
            }
        }
        .buttonStyle(PPMenuCardButtonStyle(scaleAmount: 0.975))
        .accessibilityLabel(label)
    }

    private var profileTitleBlock: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(loc("profile_overview_title"))
                .font(PPUserMenuFont.black(size: PPMenuPhoneTypographyMetrics.pageTitle, relativeTo: .largeTitle))
                .foregroundStyle(Color.ppTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            Text(loc("profile_overview_subtitle"))
                .font(PPUserMenuFont.regular(size: 15, relativeTo: .subheadline))
                .foregroundStyle(Color.ppTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var profileHeroAvatar: some View {
        PPProfileOverviewAvatar(
            url: state.avatarURL,
            displayName: state.displayName,
            isLoggedIn: state.isLoggedIn
        ) {
            onAction(state.isLoggedIn ? .profile : .login)
        }
    }

    private var profileIdentityDetails: some View {
        VStack(alignment: .leading, spacing: PPSpace.xs) {
            HStack(alignment: .firstTextBaseline, spacing: PPSpace.xs) {
                Text(verbatim: state.isLoggedIn ? state.displayName : loc("profile_overview_guest_name"))
                    .font(PPUserMenuFont.bold(size: PPMenuPhoneTypographyMetrics.identityTitle, relativeTo: .title2))
                    .foregroundStyle(Color.ppTextPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .layoutPriority(1)

                if state.isLoggedIn && state.isVerified {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.ppPrimary)
                        .accessibilityLabel(loc("profile_overview_account_verified"))
                }
            }

            Text(verbatim: state.isLoggedIn ? state.profileHandle : loc("profile_overview_guest_handle"))
                .font(PPUserMenuFont.regular(size: PPMenuPhoneTypographyMetrics.body, relativeTo: .subheadline))
                .foregroundStyle(Color.ppTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .environment(\.layoutDirection, .leftToRight)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var profilePhoneIdentity: some View {
        HStack(spacing: PPSpace.sm) {
            Image(systemName: "iphone")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Color.ppTextSecondary)
                .accessibilityHidden(true)

            Text(verbatim: state.phoneNumber)
                .font(PPUserMenuFont.medium(size: 15, relativeTo: .body))
                .foregroundStyle(Color.ppTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .environment(\.layoutDirection, .leftToRight)
        }
        .accessibilityElement(children: .combine)
    }

    private var profileCountryIdentity: some View {
        Button {
            onAction(.profileCountry)
        } label: {
            HStack(spacing: PPSpace.sm) {
                Image(systemName: "globe")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Color.ppTextSecondary)
                    .accessibilityHidden(true)

                Text(verbatim: state.countryName.isEmpty
                     ? loc("profile_overview_country")
                     : state.countryName)
                    .font(PPUserMenuFont.medium(size: 15, relativeTo: .body))
                    .foregroundStyle(Color.ppTextPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                Image(systemName: "chevron.forward")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.ppPrimary)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(PPMenuCardButtonStyle(scaleAmount: 0.99))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(loc("profile_overview_country"))
        .accessibilityValue(state.countryName.isEmpty
                            ? loc("profile_overview_missing_value")
                            : state.countryName)
        .accessibilityHint(loc("profile_overview_open_hint"))
    }

    private var profileIdentityLayout: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            if usesStackedLayout {
                VStack(alignment: .leading, spacing: PPSpace.sm) {
                    profileHeroAvatar
                    profileIdentityDetails
                }
            } else {
                HStack(alignment: .center, spacing: PPSpace.md) {
                    profileHeroAvatar
                        .fixedSize(horizontal: true, vertical: true)
                    profileIdentityDetails
                }
            }

            if state.isLoggedIn {
                if usesStackedLayout {
                    VStack(alignment: .leading, spacing: PPSpace.xs) {
                        profileCountryIdentity
                        if !state.phoneNumber.isEmpty {
                            profilePhoneIdentity
                        }
                    }
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: PPSpace.md) {
                            profileCountryIdentity
                            if !state.phoneNumber.isEmpty {
                                Spacer(minLength: PPSpace.sm)
                                profilePhoneIdentity
                            }
                        }
                        VStack(alignment: .leading, spacing: PPSpace.xs) {
                            profileCountryIdentity
                            if !state.phoneNumber.isEmpty {
                                profilePhoneIdentity
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var profileCompletionSummary: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            HStack(alignment: .center, spacing: PPSpace.sm) {
                if state.missingProfileFields.isEmpty {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(Color.ppSuccess)
                        .accessibilityHidden(true)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(loc("profile_overview_profile_completion"))
                        .font(PPUserMenuFont.bold(size: 15.5, relativeTo: .body))
                        .foregroundStyle(Color.ppTextPrimary)

                    Text(loc(state.missingProfileFields.isEmpty
                             ? "user_menu_completion_done"
                             : "user_menu_completion_remaining"))
                        .font(PPUserMenuFont.regular(size: 13, relativeTo: .caption))
                        .foregroundStyle(Color.ppTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: PPSpace.xs)

                Text(profileCompletionText)
                    .font(PPUserMenuFont.bold(size: 21, relativeTo: .title2))
                    .foregroundStyle(state.missingProfileFields.isEmpty ? Color.ppSuccess : Color.ppPrimary)
                    .monospacedDigit()
                    .fixedSize()
            }
            .accessibilityElement(children: .combine)

            if !state.missingProfileFields.isEmpty {
                PPProfileOverviewProgressBar(value: state.profileCompletion)
                profileCompletionNudge
            }
        }
    }

    @ViewBuilder
    private var profileCompletionNudge: some View {
        if !state.missingProfileFields.isEmpty {
            HStack(alignment: .center, spacing: 9) {
                Image(systemName: state.missingProfileFields.first?.symbol ?? "person.crop.circle.badge.questionmark")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Color.ppPrimary)
                    .frame(width: 30, height: 30)
                    .background(Color.ppPrimary.opacity(0.09), in: RoundedRectangle(cornerRadius: PPMenuPhoneSurfaceTokens.icon, style: .continuous))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(loc("user_menu_completion_missing_title"))
                        .font(PPUserMenuFont.bold(size: 13.5, relativeTo: .footnote))
                        .foregroundStyle(Color.ppTextPrimary)

                    Text(state.missingProfileFields.map { loc($0.titleKey) }
                        .joined(separator: state.isArabic ? "، " : ", "))
                        .font(PPUserMenuFont.regular(size: 12.5, relativeTo: .caption))
                        .foregroundStyle(Color.ppTextSecondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 4)

                Button {
                    onAction(.profile)
                } label: {
                    HStack(spacing: 5) {
                        Text(loc("user_menu_completion_action"))
                            .font(PPUserMenuFont.bold(size: 12.5, relativeTo: .caption))
                            .lineLimit(1)
                            .minimumScaleFactor(0.84)

                        Image(systemName: "chevron.forward")
                            .font(.system(size: 11, weight: .semibold))
                            .accessibilityHidden(true)
                    }
                    .foregroundStyle(Color.ppPrimary)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PPMenuCardButtonStyle(scaleAmount: 0.98))
                .accessibilityHint(loc("profile_overview_open_hint"))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Color.ppPrimary.opacity(0.065), in: RoundedRectangle(cornerRadius: PPMenuPhoneSurfaceTokens.nested, style: .continuous))
        }
    }

    private var profileHeroCard: some View {
        VStack(spacing: 0) {
            VStack(spacing: PPSpace.md) {
                profileIdentityLayout

                if state.isLoggedIn {
                    Rectangle()
                        .fill(Color.ppSurfaceBorder.opacity(0.78))
                        .frame(height: 1)

                    profileCompletionSummary
                } else {
                    Button {
                        onAction(.login)
                    } label: {
                        HStack(spacing: 8) {
                            Text(loc("profile_overview_sign_in"))
                                .font(PPUserMenuFont.bold(size: 16, relativeTo: .body))

                            Image(systemName: "arrow.forward")
                                .font(.system(size: 13, weight: .semibold))
                        }
                        .foregroundStyle(Color.ppPrimary)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(Color.ppPrimary.opacity(0.09), in: RoundedRectangle(cornerRadius: PPMenuPhoneSurfaceTokens.nested, style: .continuous))
                    }
                    .buttonStyle(PPMenuCardButtonStyle(scaleAmount: 0.99))
                }
            }
            .padding(.horizontal, PPMenuPhoneSurfaceTokens.cardPadding)
            .padding(.top, PPMenuPhoneSurfaceTokens.cardPadding)
            .padding(.bottom, PPSpace.md)

            profileQuickActionsContent
                .padding(.horizontal, PPSpace.md)
                .padding(.bottom, PPSpace.md)
        }
        .background(Color.ppMenuCardSurface, in: RoundedRectangle(cornerRadius: PPMenuPhoneSurfaceTokens.hero, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: PPMenuPhoneSurfaceTokens.hero, style: .continuous)
                .stroke(Color.ppSurfaceBorder.opacity(contrast == .increased ? 1 : 0.72), lineWidth: 1)
        }
        .padding(.horizontal, PPMenuPhoneSurfaceTokens.horizontal)
    }

    private var profileCompletionText: String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: state.languageCode)
        formatter.numberStyle = .decimal
        let number = formatter.string(from: NSNumber(value: state.profileCompletion)) ?? "\(state.profileCompletion)"
        return "\(number)%"
    }

    private var heroProfileVitrine: some View {
        profileHeroCard
    }

    // ORION workspace dock: three equal destinations, one tap each.
    // Reflow rather than compress the Arabic or English labels.
    private var profileQuickActionsContent: some View {
        Group {
            if usesStackedLayout {
                VStack(spacing: PPSpace.sm) {
                    profileShortcutButtons(stacked: true)
                }
            } else if #available(iOS 16.0, *) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: PPSpace.sm) {
                        profileShortcutButtons(stacked: false)
                    }
                    .fixedSize(horizontal: false, vertical: true)

                    VStack(spacing: PPSpace.sm) {
                        profileShortcutButtons(stacked: true)
                    }
                }
            } else {
                VStack(spacing: PPSpace.sm) {
                    profileShortcutButtons(stacked: true)
                }
            }
        }
    }

    @ViewBuilder
    private func profileShortcutButtons(stacked: Bool) -> some View {
        profileShortcutButton(
            symbol: "square.and.pencil",
            title: loc("profile_overview_edit_profile"),
            tint: Color.ppMenuProfileAccent,
            identifier: "menu.hero.shortcut.profile",
            stacked: stacked
        ) { onAction(state.isLoggedIn ? .profile : .login) }

        profileShortcutButton(
            symbol: "mappin.and.ellipse",
            title: loc("profile_overview_saved_addresses"),
            tint: Color.ppMenuAddressAccent,
            identifier: "menu.hero.shortcut.addresses",
            stacked: stacked
        ) { onAction(state.isLoggedIn ? .savedAddresses : .login) }

        profileShortcutButton(
            symbol: "pawprint",
            title: loc("profile_overview_my_pets"),
            tint: Color.ppMenuPetsAccent,
            identifier: "menu.hero.shortcut.pets",
            stacked: stacked
        ) { onAction(state.isLoggedIn ? .pets : .login) }
    }

    private func profileShortcutButton(
        symbol: String,
        title: String,
        tint: Color,
        identifier: String,
        stacked: Bool,
        action: @escaping () -> Void
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous)
        let glyph = Image(systemName: symbol)
            .font(.system(size: 23, weight: .medium))
            .foregroundStyle(tint)
            .frame(width: 28, height: 28, alignment: .leading)
            .accessibilityHidden(true)
        let direction = Image(systemName: "chevron.forward")
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(Color.ppTextSecondary)
            .accessibilityHidden(true)

        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        } label: {
            Group {
                if stacked {
                    HStack(spacing: PPSpace.md) {
                        glyph
                        Text(verbatim: title)
                            .font(PPUserMenuFont.bold(size: 15, relativeTo: .body))
                            .foregroundStyle(Color.ppTextPrimary)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: PPSpace.xs)
                        direction
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                } else {
                    VStack(alignment: .leading, spacing: PPSpace.sm) {
                        HStack(alignment: .center, spacing: PPSpace.xs) {
                            glyph
                            Spacer(minLength: PPSpace.xs)
                            direction
                        }
                        Text(verbatim: title)
                            .font(PPUserMenuFont.bold(size: 14, relativeTo: .footnote))
                            .foregroundStyle(Color.ppTextPrimary)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, minHeight: 34, alignment: .bottomLeading)
                    }
                    .frame(minWidth: 66, idealWidth: 76, maxWidth: .infinity, alignment: .leading)
                    .frame(maxHeight: .infinity, alignment: .topLeading)
                }
            }
            .padding(PPSpace.sm)
            .background {
                // A solid semantic base makes contrast independent of backdrop.
                // The accent wash distinguishes destinations without heavy glass/blur.
                shape.fill(Color.ppSurfaceElevated)
                    .overlay {
                        shape.fill(
                            LinearGradient(
                                colors: [tint.opacity(0.15), tint.opacity(0.035)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    }
            }
            .overlay {
                shape.strokeBorder(tint.opacity(contrast == .increased ? 0.65 : 0.23), lineWidth: 1)
                    .allowsHitTesting(false)
            }
            .contentShape(shape)
        }
        .buttonStyle(PPMenuCardButtonStyle(scaleAmount: 0.98))
        .accessibilityLabel(title)
        .accessibilityHint(loc("profile_overview_open_hint"))
        .accessibilityIdentifier(identifier)
    }

    private func profileSectionHeader(title: String, subtitle: String, symbol: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Color.ppPrimary)
                .frame(width: 34, height: 34)
                .background(Color.ppPrimary.opacity(0.085), in: RoundedRectangle(cornerRadius: PPMenuPhoneSurfaceTokens.icon, style: .continuous))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title)
                    .font(PPUserMenuFont.bold(size: PPMenuPhoneTypographyMetrics.sectionTitle, relativeTo: .title3))
                    .foregroundStyle(Color.ppTextPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                Text(verbatim: subtitle)
                    .font(PPUserMenuFont.regular(size: PPMenuPhoneTypographyMetrics.caption, relativeTo: .caption))
                    .foregroundStyle(Color.ppTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
    }

    private func profileSummaryTile(
        symbol: String,
        title: String,
        value: String,
        forceLeftToRight: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    Image(systemName: symbol)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Color.ppTextSecondary)
                        .accessibilityHidden(true)

                    Text(verbatim: title)
                        .font(PPUserMenuFont.medium(size: 13, relativeTo: .caption))
                        .foregroundStyle(Color.ppTextSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)

                    Spacer(minLength: 0)

                    Image(systemName: "chevron.forward")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Color.ppTextSecondary.opacity(0.85))
                        .accessibilityHidden(true)
                }

                Text(verbatim: value.isEmpty ? loc("profile_overview_missing_value") : value)
                    .font(PPUserMenuFont.bold(size: 15, relativeTo: .body))
                    .foregroundStyle(Color.ppTextPrimary)
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                    .minimumScaleFactor(0.86)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .environment(\.layoutDirection, forceLeftToRight ? .leftToRight : layoutDirection)
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 74, alignment: .leading)
            .background(Color.ppSurface.opacity(0.46), in: RoundedRectangle(cornerRadius: PPMenuPhoneSurfaceTokens.nested, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: PPMenuPhoneSurfaceTokens.nested, style: .continuous))
        }
        .buttonStyle(PPMenuCardButtonStyle(scaleAmount: 0.995))
        .accessibilityLabel(title)
        .accessibilityValue(value.isEmpty ? loc("profile_overview_missing_value") : value)
        .accessibilityHint(loc("profile_overview_open_hint"))
    }

    private var accountSummarySection: some View {
        VStack(alignment: .leading, spacing: PPMenuPhoneSurfaceTokens.sectionSpacing) {
            profileSectionHeader(
                title: loc("profile_overview_personal_info"),
                subtitle: loc("profile_overview_personal_info_subtitle"),
                symbol: "person.text.rectangle"
            )

            if usesStackedLayout {
                VStack(spacing: 8) {
                    profileSummaryTile(
                        symbol: "person",
                        title: loc("profile_overview_name"),
                        value: state.displayName
                    ) { onAction(.profile) }

                    profileSummaryTile(
                        symbol: "flag",
                        title: loc("profile_overview_country"),
                        value: state.countryName
                    ) { onAction(.profileCountry) }

                    profileSummaryTile(
                        symbol: "iphone",
                        title: loc("profile_overview_phone"),
                        value: state.phoneNumber,
                        forceLeftToRight: true
                    ) { onAction(.profile) }
                }
            } else {
                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        profileSummaryTile(
                            symbol: "person",
                            title: loc("profile_overview_name"),
                            value: state.displayName
                        ) { onAction(.profile) }

                        profileSummaryTile(
                            symbol: "flag",
                            title: loc("profile_overview_country"),
                            value: state.countryName
                        ) { onAction(.profileCountry) }
                    }

                    profileSummaryTile(
                        symbol: "iphone",
                        title: loc("profile_overview_phone"),
                        value: state.phoneNumber,
                        forceLeftToRight: true
                    ) { onAction(.profile) }
                }
            }
        }
        .padding(PPMenuPhoneSurfaceTokens.cardPadding)
        .background(profileCardSurface)
        .padding(.horizontal, PPMenuPhoneSurfaceTokens.horizontal)
    }

    private var profileCardSurface: some View {
        RoundedRectangle(cornerRadius: PPMenuPhoneSurfaceTokens.card, style: .continuous)
            .fill(Color.ppMenuCardSurface)
            .overlay {
                RoundedRectangle(cornerRadius: PPMenuPhoneSurfaceTokens.card, style: .continuous)
                    .stroke(Color.ppSurfaceBorder.opacity(contrast == .increased ? 1 : 0.72), lineWidth: 1)
            }
    }

    private func menuSectionHeading(title: String, symbol: String, tint: Color = .ppPrimary) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: PPMenuPhoneIconMetrics.section, weight: .semibold))
                .foregroundStyle(tint)
                .accessibilityHidden(true)

            Text(verbatim: title)
                .font(PPUserMenuFont.bold(size: PPMenuPhoneTypographyMetrics.sectionTitle, relativeTo: .title3))
                .foregroundStyle(Color.ppTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, PPMenuPhoneSurfaceTokens.horizontal)
    }

    private var activitySection: some View {
        VStack(alignment: .leading, spacing: PPMenuPhoneSurfaceTokens.sectionSpacing) {
            menuSectionHeading(title: loc("user_menu_activity_section"), symbol: "square.grid.2x2.fill")

            if usesStackedLayout {
                VStack(spacing: 0) {
                    activityCartRow
                    menuRowDivider
                    activityOrdersRow
                    menuRowDivider
                    activityFavoritesRow
                    menuRowDivider
                    activityAdsRow
                    menuRowDivider
                    activityPurchasedRow

                    if state.isProductionActive {
                        menuRowDivider
                        activityProductionRow
                    }
                }
                .background { menuGroupedSurface }
                .padding(.horizontal, PPMenuPhoneSurfaceTokens.horizontal)
            } else {
                activityGrid

                VStack(spacing: 0) {
                    activityPurchasedRow

                    if state.isProductionActive {
                        menuRowDivider
                        activityProductionRow
                    }
                }
                .background { menuGroupedSurface }
                .padding(.horizontal, PPMenuPhoneSurfaceTokens.horizontal)
            }
        }
    }

    private var activityGrid: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                PPMenuActivityTile(
                    icon: "cart.fill",
                    titleKey: "Cart",
                    subtitleKey: "user_menu_cart_subtitle",
                    tint: Color.ppSuccess,
                    badgeCount: state.cartCount
                ) { onAction(.cart) }

                Divider()
                    .padding(.vertical, 12)

                PPMenuActivityTile(
                    icon: "bag.fill",
                    titleKey: "OrderHistory",
                    subtitleKey: "user_menu_orders_subtitle",
                    tint: Color.ppPrimary,
                    badgeCount: state.activeOrdersCount
                ) { onAction(.orders) }
            }

            Divider()
                .padding(.horizontal, 12)

            HStack(spacing: 0) {
                PPMenuActivityTile(
                    icon: "star.fill",
                    titleKey: "showfav",
                    subtitleKey: "user_menu_favorites_subtitle",
                    tint: Color.ppWarning,
                    badgeCount: state.favoritesCount
                ) { onAction(.favorites) }

                Divider()
                    .padding(.vertical, 12)

                PPMenuActivityTile(
                    icon: "megaphone.fill",
                    titleKey: "myadsTitle",
                    subtitleKey: "user_menu_ads_subtitle",
                    tint: Color.ppCareAccent,
                    badgeCount: state.myAdsCount
                ) { onAction(.myAds) }
            }
        }
        .background { menuGroupedSurface }
        .padding(.horizontal, PPMenuPhoneSurfaceTokens.horizontal)
    }

    private var activityCartRow: some View {
        PPActivityMenuRow(
            icon: "cart.fill",
            titleKey: "Cart",
            subtitleKey: "user_menu_cart_subtitle",
            tint: Color.ppSuccess,
            badgeCount: state.cartCount,
            grouped: true,
            phonePresentation: true
        ) { onAction(.cart) }
    }

    private var activityOrdersRow: some View {
        PPActivityMenuRow(
            icon: "bag.fill",
            titleKey: "OrderHistory",
            subtitleKey: "user_menu_orders_subtitle",
            tint: Color.ppPrimary,
            badgeCount: state.activeOrdersCount,
            grouped: true,
            phonePresentation: true
        ) { onAction(.orders) }
    }

    private var activityFavoritesRow: some View {
        PPActivityMenuRow(
            icon: "star.fill",
            titleKey: "showfav",
            subtitleKey: "user_menu_favorites_subtitle",
            tint: Color.ppWarning,
            badgeCount: state.favoritesCount,
            grouped: true,
            phonePresentation: true
        ) { onAction(.favorites) }
    }

    private var activityAdsRow: some View {
        PPActivityMenuRow(
            icon: "circle.hexagonpath.fill",
            titleKey: "myadsTitle",
            subtitleKey: "user_menu_ads_subtitle",
            tint: Color.purple,
            badgeCount: state.myAdsCount,
            grouped: true,
            phonePresentation: true
        ) { onAction(.myAds) }
    }

    private var activityPurchasedRow: some View {
        PPActivityMenuRow(
            icon: "bag.badge.plus",
            titleKey: "purchased_profile_menu_title",
            subtitleKey: "user_menu_purchased_subtitle",
            tint: Color.ppInfo,
            grouped: true,
            phonePresentation: true
        ) { onAction(.purchased) }
    }

    private var activityProductionRow: some View {
        PPActivityMenuRow(
            icon: "doc.on.doc.fill",
            titleKey: "showProdection",
            subtitleKey: "user_menu_production_subtitle",
            tint: Color.ppPremiumAccent,
            grouped: true,
            phonePresentation: true
        ) { onAction(.production) }
    }

    private var quickAccessMatrix: some View {
        VStack(alignment: .leading, spacing: PPMenuPhoneSurfaceTokens.sectionSpacing) {
            menuSectionHeading(title: loc("user_menu_quick_access_title"), symbol: "slider.horizontal.3")

            VStack(spacing: 0) {
                PPUserMenuPreferenceRow(
                    icon: state.appearanceIcon,
                    title: loc("quick_access_desc_appearance"),
                    value: String(format: loc("user_menu_switch_to_format"), loc(state.appearanceTitleKey)),
                    tint: state.appearanceTint
                ) { onAction(.toggleAppearance) }

                menuRowDivider

                PPUserMenuPreferenceRow(
                    icon: "globe",
                    title: loc("quick_access_desc_language"),
                    value: String(format: loc("user_menu_switch_to_format"), loc(state.languageTitleKey)),
                    tint: Color.ppInfo
                ) { onAction(.switchLanguage) }

                menuRowDivider

                PPUserMenuPreferenceRow(
                    icon: "bell",
                    title: loc("quick_access_desc_notifications"),
                    value: state.notificationsAuthorized ? loc("settings_studio_notifications_enabled") : loc("user_menu_quick_access_alerts", alter: "Allow Alerts"),
                    tint: state.notificationsAuthorized ? Color.ppSuccess : Color.ppTextSecondary
                ) { onAction(.requestNotifications) }

                menuRowDivider

                PPUserMenuPreferenceRow(
                    icon: "location",
                    title: loc("quick_access_desc_location"),
                    value: "\(state.countryFlag) \(state.countryCode)",
                    tint: Color.ppCareAccent
                ) { onAction(.requestLocation) }
            }
            .background { menuGroupedSurface }
            .padding(.horizontal, PPMenuPhoneSurfaceTokens.horizontal)

            PPMarketplaceAccentModeControl(
                usesCategoryColors: state.usesCategoryAccentColors,
                phonePresentation: true
            ) { usesCategoryColors in
                onAction(usesCategoryColors ? .setCategoryAccentColors : .setBrandAccentColors)
            }
            .padding(.horizontal, PPMenuPhoneSurfaceTokens.horizontal)
        }
    }

    private var toolsSection: some View {
        VStack(alignment: .leading, spacing: PPMenuPhoneSurfaceTokens.sectionSpacing) {
            menuSectionHeading(title: loc("user_menu_tools_section"), symbol: "gearshape.fill")

            VStack(spacing: 0) {
                PPActivityMenuRow(
                    icon: "gearshape.fill",
                    titleKey: "Setting",
                    subtitleKey: "user_menu_settings_subtitle",
                    tint: Color.gray,
                    grouped: true,
                    phonePresentation: true
                ) { onAction(.settings) }

                menuRowDivider

                PPActivityMenuRow(
                    icon: "person.crop.circle.badge.questionmark",
                    titleKey: "supprot",
                    subtitleKey: "user_menu_support_subtitle",
                    tint: Color.ppCareAccent,
                    grouped: true,
                    phonePresentation: true
                ) { onAction(.support) }
            }
            .background { menuGroupedSurface }
            .padding(.horizontal, PPMenuPhoneSurfaceTokens.horizontal)

            if state.isLoggedIn {
                PPActivityMenuRow(
                    icon: "rectangle.portrait.and.arrow.right",
                    titleKey: "logout",
                    subtitleKey: "user_menu_logout_subtitle",
                    tint: Color.ppError,
                    isDestructive: true,
                    grouped: false,
                    phonePresentation: true
                ) { onAction(.logout) }
                .padding(.horizontal, PPMenuPhoneSurfaceTokens.horizontal)
            }
        }
    }

    private var menuRowDivider: some View {
        Divider().padding(.leading, 60).accessibilityHidden(true)
    }

    private var menuGroupedSurface: some View {
        RoundedRectangle(cornerRadius: PPMenuPhoneSurfaceTokens.card, style: .continuous)
            .fill(Color.ppMenuCardSurface)
            .overlay {
                if contrast == .increased {
                    RoundedRectangle(cornerRadius: PPMenuPhoneSurfaceTokens.card, style: .continuous)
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
                .background(Color.clear)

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
                .background(Color.clear)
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
            .background(Capsule().fill(Color.ppMenuCardSurface))
            .overlay(Capsule().strokeBorder(Color.ppSurfaceBorder, lineWidth: 0.8))
        }
    }

    // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    // MARK: - SIDEBAR PROFILE VITRINE
    // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

    private var padProfileVitrine: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color.ppMenuCardSurface)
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

                if state.isLoggedIn {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(loc("profile_overview_profile_completion"))
                                .font(PPUserMenuFont.bold(size: 15))
                                .foregroundStyle(Color.ppTextPrimary)
                            Spacer()
                            Text((Double(state.profileCompletion) / 100).formatted(.percent.precision(.fractionLength(0)).locale(Locale(identifier: state.languageCode))))
                                .font(PPUserMenuFont.bold(size: 17))
                                .foregroundStyle(Color.ppPrimary)
                        }
                        PPProfileOverviewProgressBar(value: state.profileCompletion)
                        PPMenuCompletionChecklist(fields: state.missingProfileFields, showsAction: false) {
                            onAction(.profile)
                        }
                    }
                }

                Button(action: {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    onAction(state.isLoggedIn ? .profile : .login)
                }) {
                    HStack(spacing: 8) {
                        Image(systemName: state.isLoggedIn ? "square.and.pencil" : "person.crop.circle.badge.plus")
                            .font(.system(size: 14, weight: .bold))
                        Text(state.isLoggedIn
                             ? loc(state.missingProfileFields.isEmpty ? "user_menu_profile_action" : "user_menu_completion_action")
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
                    .fill(Color.ppMenuCardSurface)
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
                RoundedRectangle(cornerRadius: PPMenuSurfaceTokens.nested, style: .continuous)
                    .fill(Color.ppMenuCardSurface)
                    .overlay(
                        RoundedRectangle(cornerRadius: PPMenuSurfaceTokens.nested, style: .continuous)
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
                .fill(Color.ppMenuCardSurface)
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
                    RoundedRectangle(cornerRadius: PPMenuSurfaceTokens.option, style: .continuous)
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
                RoundedRectangle(cornerRadius: PPMenuSurfaceTokens.nested, style: .continuous)
                    .fill(Color.ppMenuCardSurface)
                    .overlay(
                        RoundedRectangle(cornerRadius: PPMenuSurfaceTokens.nested, style: .continuous)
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
        .background(Color.homeCanvas.ignoresSafeArea())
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
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleCurrentUserDidSync),
            name: NSNotification.Name("PPUserManagerDidSyncCurrentUserNotification"),
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(refreshNotificationAuthorization),
            name: UIApplication.didBecomeActiveNotification,
            object: nil
        )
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

    @objc private func handleCurrentUserDidSync() {
        DispatchQueue.main.async { [weak self] in
            self?.refreshState()
        }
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

    @objc private func refreshNotificationAuthorization() {
        UNUserNotificationCenter.current().getNotificationSettings { [weak self] settings in
            let status = settings.authorizationStatus
            let authorized = status == .authorized || status == .provisional || status == .ephemeral
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.state.notificationsAuthorized = authorized
                self.state.notificationBadgeCount = max(0, UIApplication.shared.applicationIconBadgeNumber)
            }
        }
    }

    @objc public func refreshState() {
        refreshNotificationAuthorization()
        // Sync with UserManager
        let user = UserManager.shared().currentUser
        let loggedIn = (user != nil)
        state.isLoggedIn = loggedIn

        state.notificationBadgeCount = max(0, UIApplication.shared.applicationIconBadgeNumber)

        if let user = user {
            let bestName = user.ppBestDisplayName().trimmingCharacters(in: .whitespacesAndNewlines)
            let storedEmail = user.userEmail.trimmingCharacters(in: .whitespacesAndNewlines)
            let storedPhone = (user.mobileNo ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let email = storedEmail.isEmpty
                ? (Auth.auth().currentUser?.email ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                : storedEmail
            let phone = storedPhone.isEmpty
                ? (Auth.auth().currentUser?.phoneNumber ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                : storedPhone
            let username = user.userName.trimmingCharacters(in: .whitespacesAndNewlines)
            let firstName = ((user.value(forKey: "FirstName") as? String) ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let lastName = ((user.value(forKey: "LastName") as? String) ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            // The Objective-C importer exposes safeUserCountryModel as safeUser().
            // Country data is nullable until the address database has finished loading.
            let countryModel = CountryModel.safeUser()
            let savedCountryID = (user.value(forKey: "CountryID") as? NSNumber)?.intValue ?? 0
            let pickerCountryName = CountryModel.profileCountryName(forID: savedCountryID)
            let country = (savedCountryID > 0
                           ? (!pickerCountryName.isEmpty ? pickerCountryName :
                              (countryModel?.countryID == savedCountryID ? (countryModel?.name ?? "") : ""))
                           : "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let handleSource = username.isEmpty
                ? bestName.replacingOccurrences(of: " ", with: "")
                : username

            // Score the actual account data, never the device's inferred country.
            let avatarURL = user.userImageUrl
            let completion = PPMenuCompletionAssessment(
                username: username, firstName: firstName, lastName: lastName,
                phone: phone, countryID: savedCountryID, avatarURL: avatarURL
            )

            state.displayName = !bestName.isEmpty ? bestName : "Pure Pets"
            state.profileHandle = handleSource.isEmpty
                ? ""
                : (handleSource.hasPrefix("@") ? handleSource : "@\(handleSource)")
            state.phoneNumber = phone
            state.countryName = country
            state.missingProfileFields = completion.missing
            state.isVerified = user.isVerified
            state.avatarURL = avatarURL
            state.metaInfo = !email.isEmpty ? email : phone
            state.isProductionActive = (user.prodectionStatus.lowercased() == "active")
        } else {
            state.displayName = "Pure Pets"
            state.profileHandle = ""
            state.phoneNumber = ""
            state.countryName = ""
            state.missingProfileFields = PPMenuCompletionField.allCases
            state.isVerified = false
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
