import SwiftUI
import UIKit

/// Layout constants for the Living-Companion-OFF hero (`referenceLayout == true`).
/// Keeps both `.pet` and `.marketplace` spreads aligned on the same plate
/// geometry, typographic hierarchy, and 4/8pt vertical rhythm.
private enum OffHeroMetrics {
    static let horizontalInset: CGFloat = PPSpace.base
    static let topSectionVerticalPadding: CGFloat = PPSpace.md
    static let scopeToTabsSpacing: CGFloat = 0
    static let tabsToSpreadSpacing: CGFloat = PPSpace.xs
    static let scopeToSpreadSpacing: CGFloat = PPSpace.md
    static let spreadColumnSpacing: CGFloat = PPSpace.md
    static let titleToSubtitleSpacing: CGFloat = PPSpace.xs
    static let middleSectionCornerRadius: CGFloat = PPCorner.small
    static let middleSectionHorizontalInset: CGFloat = PPSpace.md
    static let middleSectionOuterVerticalPadding: CGFloat = PPSpace.sm
    static let middleSectionInnerHorizontalPadding: CGFloat = PPSpace.md
    static let middleSectionInnerVerticalPadding: CGFloat = PPSpace.xs + PPSpace.xxs
    static let footerVerticalPadding: CGFloat = PPSpace.md

    static let plateRatio: CGFloat = 0.40
    static let plateMinSide: CGFloat = 108
    static let plateMaxCompact: CGFloat = 148
    static let plateMaxRegular: CGFloat = 250
    static let stackCardRatio: CGFloat = 0.79
    static let stackOuterPadding: CGFloat = 8
    static let categoryArtworkInsetRatio: CGFloat = 0.88

    static func stackCardSide(for plateSide: CGFloat) -> CGFloat {
        plateSide * stackCardRatio
    }

    static func plateFrameSide(for plateSide: CGFloat) -> CGFloat {
        plateSide + stackOuterPadding
    }
}

/// The page control, swipe and automatic advance all read the Home store's cursor.
@available(iOS 15.0, *)
struct HomeCompanionIndexPages: View {
    let pages: [HomeHeroPage]
    let selectedIndex: Int
    let selectedCategory: HomeCategoryModel?
    let direction: Int
    let onSelect: (Int) -> Void
    let onAdvance: (Int) -> Void
    let onPrimary: (HomeHeroPage) -> Void
    let onSecondary: (HomeHeroPage) -> Void
    let onInteractionChanged: (Bool) -> Void
    var referenceLayout = false
    var scopeDetail = ""
    var pets: [HomePetModel] = []
    var selectedPet: HomePetModel? = nil
    var petAccent: UIColor = .ppPrimary
    var isBrowsingAllCategories = false
    var onSelectPet: (HomePetModel) -> Void = { _ in }
    var onEditPet: () -> Void = {}
    var onOpenProfiles: () -> Void = {}
    var onBrowseAllCategories: (() -> Void)? = nil

    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var width: CGFloat = 0

    private var artSide: CGFloat {
        let available = width > 0 ? width : 320
        return min(sizeClass == .regular ? 120 : 88, max(72, available * 0.265))
    }

    /// Equal plate dimension shared by both the pet profile plate and the pet
    /// category image plate when Living Companion is OFF.
    private var referencePlateSide: CGFloat {
        let available = width > 0 ? width : 340
        let maxSide: CGFloat = sizeClass == .regular
            ? OffHeroMetrics.plateMaxRegular
            : OffHeroMetrics.plateMaxCompact
        let scaled = (available * OffHeroMetrics.plateRatio).rounded(.down)
        return min(maxSide, max(OffHeroMetrics.plateMinSide, scaled))
    }

    private var showsArtwork: Bool {
        !typeSize.isAccessibilitySize && (width == 0 || width >= 256)
    }

    private var appForegroundColor: Color {
        Color(uiColor: UIColor(named: "AppForegroundColor") ?? .ppForeground)
    }

    var body: some View {
        if let page = pages.indices.contains(selectedIndex) ? pages[selectedIndex] : pages.first {
            Group {
                if referenceLayout {
                    referenceBody(page)
                } else {
                    legacyBody(page)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                GeometryReader { bounds in
                    Color.clear
                        .onAppear { width = bounds.size.width }
                        .onChange(of: bounds.size.width) { width = $0 }
                }
            }
            .onDisappear { onInteractionChanged(false) }
        } else {
            HomeHeroV2Skeleton(height: 160)
                .redacted(reason: .placeholder)
                .accessibilityHidden(true)
        }
    }

    private func legacyBody(_ page: HomeHeroPage) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            spread(page, showsPageIndex: true)
                .padding(.top, PPSpace.xxs)
                .padding(.bottom, PPSpace.xxs)
                .modifier(HomeHeroV2PagingGestureModifier(
                    isEnabled: pages.count > 1, selectedIndex: selectedIndex,
                    pageCount: pages.count, layoutDirection: layoutDirection,
                    onSelect: onSelect, onAdvance: onAdvance,
                    onInteractionChanged: onInteractionChanged
                ))

            Divider().accessibilityHidden(true)
            routeLine(page)
        }
    }

    private func referenceBody(_ page: HomeHeroPage) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            referenceTopSection(page)

            offHeroHairline(opacity: 0.65)

            referenceMiddleSection(page)

            offHeroHairline(opacity: 0.45)

            HomeCompanionIdentity(
                pets: pets,
                selectedPet: selectedPet,
                accent: petAccent,
                compact: true,
                offHeroLayout: true,
                onSelect: onSelectPet,
                onEdit: onEditPet,
                onOpenProfiles: onOpenProfiles,
                isBrowsingAllCategories: isBrowsingAllCategories,
                onBrowseAllCategories: onBrowseAllCategories
            )
            .padding(.horizontal, OffHeroMetrics.horizontalInset)
            .padding(.vertical, OffHeroMetrics.footerVerticalPadding)
            .background(Color.ppWarmPorcelain.opacity(scheme == .dark ? 0.36 : 0.48))
        }
    }

    private func offHeroHairline(opacity: Double) -> some View {
        Rectangle()
            .fill(contrast == .increased ? Color.ppTextPrimary : Color.ppSeparator.opacity(opacity))
            .frame(height: contrast == .increased ? 1.5 : 0.5)
            .accessibilityHidden(true)
    }

    private var middleSectionShape: RoundedRectangle {
        RoundedRectangle(
            cornerRadius: OffHeroMetrics.middleSectionCornerRadius,
            style: .continuous
        )
    }

    private func referenceMiddleSection(_ page: HomeHeroPage) -> some View {
        let shape = middleSectionShape
        return routeLine(page)
            .padding(.horizontal, OffHeroMetrics.middleSectionInnerHorizontalPadding)
            .padding(.vertical, OffHeroMetrics.middleSectionInnerVerticalPadding)
            .background { offHeroBrandBandBackground }
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(
                    contrast == .increased ? Color.white.opacity(0.92) : Color.white.opacity(0.22),
                    lineWidth: HomeVisualTokens.cardBorderWidth(contrast: contrast)
                )
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .contentShape(shape)
            .padding(.horizontal, OffHeroMetrics.middleSectionHorizontalInset)
            .padding(.vertical, OffHeroMetrics.middleSectionOuterVerticalPadding)
            .accessibilityElement(children: .contain)
    }

    private var offHeroBrandBandBackground: some View {
        let isRTL = layoutDirection == .rightToLeft
        let start = UnitPoint(x: isRTL ? 1 : 0, y: 0.2)
        let end = UnitPoint(x: isRTL ? 0 : 1, y: 0.8)

        return Group {
            if contrast == .increased {
                Color.ppPrimaryDarker
            } else {
                LinearGradient(
                    colors: [Color.ppPrimary, Color.ppPrimaryDarker],
                    startPoint: start,
                    endPoint: end
                )
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func referenceTopSection(_ page: HomeHeroPage) -> some View {
        let plateSide = referencePlateSide
        let cardSide = OffHeroMetrics.stackCardSide(for: plateSide)
        let plateOuterSide = OffHeroMetrics.plateFrameSide(for: plateSide)
        let reservesPlateLane = showsArtwork

        return VStack(alignment: .leading, spacing: 0) {
            scopeHeader

            if pages.count > 1 {
                pageIndex(active: page)
                    .padding(.top, OffHeroMetrics.scopeToTabsSpacing)
            }

            referenceSpreadTextStage(page)
                .padding(.top, pages.count > 1
                    ? OffHeroMetrics.tabsToSpreadSpacing
                    : OffHeroMetrics.scopeToSpreadSpacing)
        }
        .padding(.trailing, reservesPlateLane
            ? plateOuterSide + OffHeroMetrics.spreadColumnSpacing
            : 0)
        .frame(
            maxWidth: .infinity,
            minHeight: reservesPlateLane ? plateOuterSide : nil,
            alignment: .leading
        )
        .padding(.horizontal, OffHeroMetrics.horizontalInset)
        .padding(.vertical, OffHeroMetrics.topSectionVerticalPadding)
        .overlay(alignment: .trailing) {
            if reservesPlateLane {
                referencePlate(for: page, plateSide: plateSide, cardSide: cardSide)
                    .modifier(HomeIndexArrival(direction: direction, isRTL: layoutDirection == .rightToLeft))
                    .id(page.presentationID)
                    .transition(.identity)
                    .padding(.trailing, OffHeroMetrics.horizontalInset)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .background(appForegroundColor)
        .contentShape(Rectangle())
        .modifier(HomeHeroV2PagingGestureModifier(
            isEnabled: pages.count > 1, selectedIndex: selectedIndex,
            pageCount: pages.count, layoutDirection: layoutDirection,
            onSelect: onSelect, onAdvance: onAdvance,
            onInteractionChanged: onInteractionChanged
        ))
        .accessibilityElement(children: .contain)
    }

    private var scopeHeader: some View {
        Text(verbatim: scopeDetail)
            .font(HomeFont.medium(14))
            .foregroundStyle(contrast == .increased ? Color.ppTextPrimary : Color.ppTextSecondary)
            .multilineTextAlignment(.leading)
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("home.hero.reference.scope")
    }

    private func referenceSpreadTextStage(_ page: HomeHeroPage) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(pages) { candidate in
                referenceSpreadText(candidate)
                    .hidden()
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
            referenceSpreadText(page)
                .modifier(HomeIndexArrival(direction: direction, isRTL: layoutDirection == .rightToLeft))
                .id(page.presentationID)
                .transition(.identity)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier(page.kind == .pet
            ? "home.hero.reference.petSpread"
            : "home.hero.reference.marketplaceSpread")
    }

    @ViewBuilder
    private func referencePlate(
        for page: HomeHeroPage,
        plateSide: CGFloat,
        cardSide: CGFloat
    ) -> some View {
        if page.kind == .pet {
            HomeOffHeroPhotoStack(side: plateSide, accent: petAccent) {
                if let imageURL = page.imageURL?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !imageURL.isEmpty {
                    HomeRemoteImage(
                        urlString: imageURL,
                        placeholder: UIImage(systemName: "pawprint.fill"),
                        contentMode: .scaleAspectFill,
                        cacheKey: page.id,
                        displaySize: CGSize(width: cardSide, height: cardSide),
                        symbolTint: Color(uiColor: petAccent),
                        placeholderBackground: Color(uiColor: .ppSecondarySurface),
                        showsRetryAction: false
                    )
                } else {
                    ZStack {
                        Color(uiColor: .ppSecondarySurface)
                        Image(systemName: "pawprint.fill")
                            .font(.system(size: cardSide * 0.34, weight: .medium))
                            .foregroundStyle(Color(uiColor: petAccent))
                    }
                }
            }
        } else {
            let artworkSide = cardSide * OffHeroMetrics.categoryArtworkInsetRatio
            HomeOffHeroPhotoStack(side: plateSide, accent: artworkAccent(page)) {
                HomeHeroV2PageArtwork(
                    page: page,
                    accent: artworkAccent(page),
                    side: artworkSide,
                    category: selectedCategory,
                    usesOffHeroPhotoStack: true,
                    onOpen: { onPrimary(page) }
                )
                .frame(width: cardSide, height: cardSide, alignment: .center)
            }
        }
    }

    private func referenceSpreadText(_ page: HomeHeroPage) -> some View {
        VStack(alignment: .leading, spacing: OffHeroMetrics.titleToSubtitleSpacing) {
            Text(verbatim: page.title)
                .font(HomeFont.bold(sizeClass == .regular ? 32 : 25))
                .foregroundStyle(Color.ppTextPrimary)
                .accessibilityAddTraits(.isHeader)
            if !page.subtitle.isEmpty {
                Text(verbatim: page.subtitle)
                    .font(HomeFont.regular(sizeClass == .regular ? 18 : 15))
                    .foregroundStyle(contrast == .increased ? Color.ppTextPrimary : Color.ppTextSecondary)
            }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func pageIndex(active: HomeHeroPage) -> some View {
        let available = width > 0 ? width : 340
        let tabSpacing: CGFloat = referenceLayout
            ? (typeSize.isAccessibilitySize || available < 360 ? PPSpace.md : PPSpace.lg)
            : PPSpace.sm
        return HStack(alignment: .bottom, spacing: tabSpacing) {
            ForEach(Array(pages.enumerated()), id: \.element.id) { index, page in
                let selected = active.id == page.id
                let title = page.kind == .pet
                    ? HomeModelAdapter.localized("home_index_page_companion", fallback: "Companion")
                    : HomeModelAdapter.localized("home_index_page_shop", fallback: "Shop")
                Button { onSelect(index) } label: {
                    Group {
                        if referenceLayout {
                            VStack(alignment: .leading, spacing: PPSpace.xs) {
                                Text(verbatim: title)
                                    .font(HomeFont.semiBold(15))
                                    .foregroundStyle(selected ? Color.ppTextPrimary : Color.ppTextSecondary)
                                    .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                                    .minimumScaleFactor(typeSize.isAccessibilitySize ? 1.0 : 0.85)
                                    .fixedSize(horizontal: false, vertical: true)
                                Capsule()
                                    .fill(selected ? Color.ppAccentText : Color.clear)
                                    .frame(width: 26, height: contrast == .increased ? 3 : 2.5)
                                    .accessibilityHidden(true)
                            }
                            .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                        } else {
                            Text(verbatim: title)
                                .font(HomeFont.semiBold(16))
                                .foregroundStyle(selected ? Color.ppTextPrimary : Color.ppTextSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                                .overlay(alignment: .bottomLeading) {
                                    if selected {
                                        Capsule().fill(Color.ppAccentText)
                                            .frame(width: 23, height: contrast == .increased ? 3 : 2)
                                            .accessibilityHidden(true)
                                    }
                                }
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(HomeCardPressStyle())
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier(page.kind == .pet ? "home.hero.page.pet" : "home.hero.page.shop")
                .modifier(HomeHeroV2PagingAccessibilityModifier(
                    isEnabled: selected, selectedIndex: index, pageCount: pages.count,
                    onSelect: onSelect, onAdvance: onAdvance
                ))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func spread(_ page: HomeHeroPage, showsPageIndex: Bool = true) -> some View {
        // The index shares the text column; the artwork starts beside it instead
        // of reserving a separate row. Logical anchors mirror automatically in RTL.
        HStack(alignment: .top, spacing: PPSpace.md) {
            VStack(alignment: .leading, spacing: PPSpace.xxs) {
                if pages.count > 1 && showsPageIndex {
                    pageIndex(active: page)
                }
                ZStack(alignment: .topLeading) {
                    // Reserve the longest title/subtitle without loading hidden artwork.
                    ForEach(pages) { candidate in
                        spreadText(candidate)
                            .hidden()
                            .accessibilityHidden(true)
                            .allowsHitTesting(false)
                    }
                    spreadText(page)
                        .modifier(HomeIndexArrival(direction: direction, isRTL: layoutDirection == .rightToLeft))
                        .id(page.presentationID)
                        .transition(.identity)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)

            if showsArtwork {
                HomeHeroV2PageArtwork(
                    page: page, accent: artworkAccent(page), side: artSide,
                    category: selectedCategory, onOpen: { onPrimary(page) }
                )
                .frame(width: artSide, height: artSide)
                .padding(.top, page.kind == .marketplace ? -PPSpace.xs : 0)
                .modifier(HomeIndexArrival(direction: direction, isRTL: layoutDirection == .rightToLeft))
                .id(page.presentationID)
                .transition(.identity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func artworkAccent(_ page: HomeHeroPage) -> UIColor {
        HomeHeroV2Palette.sourceAccent(
            selectedCategory?.accent ?? UIColor(Color(hex: page.accentHex)),
            traits: UITraitCollection(userInterfaceStyle: scheme == .dark ? .dark : .light)
        )
    }

    private func spreadText(_ page: HomeHeroPage) -> some View {
        VStack(alignment: .leading, spacing: PPSpace.xs) {
            Text(verbatim: page.title)
                .font(HomeFont.bold(sizeClass == .regular ? 32 : 28))
                .foregroundStyle(Color.ppTextPrimary)
                .accessibilityAddTraits(.isHeader)
            if !page.subtitle.isEmpty {
                Text(verbatim: page.subtitle)
                    .font(HomeFont.regular(16))
                    .foregroundStyle(contrast == .increased ? Color.ppTextPrimary : Color.ppTextSecondary)
            }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func primaryTitle(_ page: HomeHeroPage) -> String {
        if referenceLayout && page.kind == .pet {
            return HomeModelAdapter.localized(
                "home_reference_view_pet",
                fallback: page.primaryTitle
            )
        }
        return page.kind == .marketplace
            ? HomeModelAdapter.localized("home_index_browse_stores", fallback: "Browse stores")
            : page.primaryTitle
    }

    private func secondaryTitle(_ page: HomeHeroPage) -> String? {
        guard let supplied = page.secondaryTitle,
              !supplied.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        switch page.kind {
        case .marketplace:
            return HomeModelAdapter.localized("home_index_browse_services", fallback: "Browse services")
        case .pet:
            return HomeModelAdapter.localized("home_index_browse_supplies", fallback: "Browse supplies")
        default:
            return supplied
        }
    }

    private func routeLabel(_ page: HomeHeroPage) -> some View {
        HStack(spacing: PPSpace.sm) {
            Text(verbatim: primaryTitle(page))
                .font(referenceLayout ? HomeFont.bold(16) : HomeFont.semiBold(18))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            if referenceLayout {
                Spacer(minLength: PPSpace.sm)
                Image(systemName: "arrow.forward")
                    .font(.system(size: 11.5, weight: .bold))
                    .frame(width: 26, height: 26)
                    .background(Color.white.opacity(contrast == .increased ? 0.26 : 0.18), in: Circle())
                    .overlay {
                        Circle()
                            .strokeBorder(Color.white.opacity(contrast == .increased ? 0.85 : 0.24), lineWidth: 0.75)
                    }
                    .accessibilityHidden(true)
            } else {
                Image(systemName: "arrow.forward")
                    .font(.footnote.weight(.semibold))
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: referenceLayout ? .infinity : nil, alignment: .leading)
    }

    private func routeLine(_ page: HomeHeroPage) -> some View {
        HStack(spacing: PPSpace.sm) {
            Button { onPrimary(page) } label: {
                ZStack(alignment: .leading) {
                    ForEach(pages) { alternate in
                        routeLabel(alternate).hidden().accessibilityHidden(true)
                    }
                    routeLabel(page)
                }
                .foregroundStyle(referenceLayout ? Color.white : Color.ppAccentText)
                .frame(maxWidth: .infinity,
                       minHeight: referenceLayout ? HomeVisualTokens.minimumTouchTarget : 48,
                       alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(HomeCardPressStyle())
            .accessibilityLabel(Text(verbatim: primaryTitle(page)))
            .accessibilityIdentifier("home.hero.primaryAction")
            if let title = secondaryTitle(page) {
                if referenceLayout {
                    Rectangle()
                        .fill(Color.white.opacity(contrast == .increased ? 0.65 : 0.24))
                        .frame(width: 1, height: 22)
                        .accessibilityHidden(true)
                }
                HomeIndexMoreMenu(title: title,
                                  tintColor: referenceLayout ? .white : .ppTextPrimary,
                                  action: { onSecondary(page) },
                                  onInteractionChanged: onInteractionChanged)
                    .frame(width: 44, height: 44)
                    .background {
                        if referenceLayout {
                            RoundedRectangle(cornerRadius: PPCorner.verysmall, style: .continuous)
                                .fill(Color.white.opacity(contrast == .increased ? 0.24 : 0.14))
                                .overlay {
                                    RoundedRectangle(cornerRadius: PPCorner.verysmall, style: .continuous)
                                        .strokeBorder(
                                            Color.white.opacity(contrast == .increased ? 0.90 : 0.26),
                                            lineWidth: contrast == .increased ? 1.5 : 0.75
                                        )
                                }
                                .frame(width: 34, height: 34)
                                .allowsHitTesting(false)
                        }
                    }
                    .padding(.trailing, referenceLayout ? -5 : 0)
            }
        }
        .padding(.vertical, referenceLayout ? 0 : PPSpace.xxs)
        .id(page.presentationID)
    }
}

/// UIKit exposes when a menu opens and closes, so the store can pause its seven-second timer
/// for the entire selection, including time spent reading the action.
@available(iOS 15.0, *)
private struct HomeIndexMoreMenu: UIViewRepresentable {
    let title: String
    var tintColor: UIColor = .ppTextPrimary
    let action: () -> Void
    let onInteractionChanged: (Bool) -> Void

    func makeUIView(context: Context) -> MenuButton {
        let button = MenuButton(type: .system)
        button.showsMenuAsPrimaryAction = true
        button.setImage(UIImage(systemName: "ellipsis"), for: .normal)
        button.setPreferredSymbolConfiguration(
            UIImage.SymbolConfiguration(textStyle: .body, scale: .medium), forImageIn: .normal
        )
        button.tintColor = tintColor
        button.accessibilityIdentifier = "home.hero.secondaryAction"
        return button
    }

    func updateUIView(_ button: MenuButton, context: Context) {
        button.tintColor = tintColor
        button.onInteractionChanged = onInteractionChanged
        button.activateItem = action
        button.accessibilityLabel = HomeModelAdapter.localized("home_provider_category_more", fallback: "More")
        button.accessibilityHint = title
        if button.menu?.children.first?.title != title {
            button.menu = UIMenu(children: [UIAction(title: title) { [weak button] _ in button?.activateItem?() }])
        }
    }

    static func dismantleUIView(_ button: MenuButton, coordinator: ()) {
        button.setMenuOpen(false)
        button.onInteractionChanged = nil
        button.activateItem = nil
    }

    final class MenuButton: UIButton {
        var onInteractionChanged: ((Bool) -> Void)?
        var activateItem: (() -> Void)?
        private var menuOpen = false

        func setMenuOpen(_ open: Bool) {
            guard open != menuOpen else { return }
            menuOpen = open
            onInteractionChanged?(open)
        }

        override func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                                             willDisplayMenuFor configuration: UIContextMenuConfiguration,
                                             animator: UIContextMenuInteractionAnimating?) {
            super.contextMenuInteraction(interaction, willDisplayMenuFor: configuration, animator: animator)
            setMenuOpen(true)
        }

        override func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                                             willEndFor configuration: UIContextMenuConfiguration,
                                             animator: UIContextMenuInteractionAnimating?) {
            super.contextMenuInteraction(interaction, willEndFor: configuration, animator: animator)
            setMenuOpen(false)
        }
    }
}

/// The approved OFF-hero F treatment: two offset sheets behind a clean photo
/// window. The content remains a normal photo/illustration; no cutout or second
/// image request is required. Logical offsets mirror in RTL.
@available(iOS 15.0, *)
private struct HomeOffHeroPhotoStack<Content: View>: View {
    let side: CGFloat
    let accent: UIColor
    let content: Content

    init(side: CGFloat, accent: UIColor, @ViewBuilder content: () -> Content) {
        self.side = side
        self.accent = accent
        self.content = content()
    }

    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var sign: CGFloat { layoutDirection == .rightToLeft ? 1 : -1 }
    private var cardSide: CGFloat { OffHeroMetrics.stackCardSide(for: side) }

    var body: some View {
        ZStack {
            HomeOffHeroStackCard()
                .fill(Color(uiColor: accent).opacity(
                    reduceTransparency ? 1 : (colorScheme == .dark ? 0.34 : 0.23)
                ))
                .frame(width: side * 0.81, height: side * 0.81)
                .rotationEffect(.degrees(-10 * sign))
                .offset(x: 4 * sign, y: 7)

            HomeOffHeroStackCard()
                .fill(Color(uiColor: .ppSecondarySurface))
                .overlay {
                    HomeOffHeroStackCard()
                        .stroke(Color(uiColor: .ppSurface).opacity(reduceTransparency ? 1 : 0.96),
                                lineWidth: 1.4)
                }
                .frame(width: cardSide, height: cardSide)
                .rotationEffect(.degrees(4 * sign))
                .offset(x: 2 * sign, y: 2)

            content
                .frame(width: cardSide, height: cardSide)
                .clipShape(HomeOffHeroStackCard())
                .overlay {
                    HomeOffHeroStackCard()
                        .stroke(Color(uiColor: .ppSurface).opacity(0.96), lineWidth: 1.25)
                }
                .rotationEffect(.degrees(4 * sign))
                .offset(x: 2 * sign, y: 2)
        }
        .frame(width: OffHeroMetrics.plateFrameSide(for: side), height: OffHeroMetrics.plateFrameSide(for: side))
        .accessibilityHidden(true)
    }
}

private struct HomeOffHeroStackCard: Shape {
    func path(in rect: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + rect.width * x, y: rect.minY + rect.height * y)
        }
        var path = Path()
        path.move(to: p(0.50, 0.015))
        path.addCurve(to: p(0.985, 0.46), control1: p(0.86, 0.015), control2: p(0.985, 0.10))
        path.addLine(to: p(0.985, 0.55))
        path.addCurve(to: p(0.50, 0.985), control1: p(0.985, 0.89), control2: p(0.87, 0.985))
        path.addCurve(to: p(0.015, 0.55), control1: p(0.13, 0.985), control2: p(0.015, 0.89))
        path.addLine(to: p(0.015, 0.46))
        path.addCurve(to: p(0.50, 0.015), control1: p(0.015, 0.10), control2: p(0.14, 0.015))
        path.closeSubpath()
        return path
    }
}

private struct HomeIndexArrival: ViewModifier {
    let direction: Int
    let isRTL: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControl
    @State private var arrived = false

    func body(content: Content) -> some View {
        let entering = direction != 0 && !arrived && !reduceMotion && !voiceOver && !switchControl
        content
            .offset(x: entering ? CGFloat(isRTL ? -direction : direction) * 8 : 0)
            .opacity(entering ? 0.78 : 1)
            .onAppear {
                withAnimation(entering ? .easeOut(duration: 0.16) : nil) { arrived = true }
            }
    }
}
