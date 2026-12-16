import SwiftUI
import UIKit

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

    private var showsArtwork: Bool {
        !typeSize.isAccessibilitySize && (width == 0 || width >= 256)
    }

    var body: some View {
        if let page = pages.indices.contains(selectedIndex) ? pages[selectedIndex] : pages.first {
            VStack(alignment: .leading, spacing: 0) {
                if referenceLayout {
                    scopeHeader
                        .padding(.horizontal, PPSpace.base)
                        .padding(.top, PPSpace.sm)
                    if pages.count > 1 {
                        pageIndex(active: page)
                            .padding(.horizontal, PPSpace.base)
                            .padding(.top, PPSpace.xxs)
                    }
                }

                Group {
                    if referenceLayout && page.kind == .pet {
                        petProfileSpread(page)
                    } else {
                        spread(page, showsPageIndex: !referenceLayout)
                    }
                }
                .padding(.horizontal, PPSpace.base)
                .padding(.top, referenceLayout ? PPSpace.xs : PPSpace.xxs)
                .padding(.bottom, referenceLayout ? PPSpace.md : PPSpace.xxs)
                .modifier(HomeHeroV2PagingGestureModifier(
                    isEnabled: pages.count > 1, selectedIndex: selectedIndex,
                    pageCount: pages.count, layoutDirection: layoutDirection,
                    onSelect: onSelect, onAdvance: onAdvance,
                    onInteractionChanged: onInteractionChanged
                ))

                Divider().accessibilityHidden(true)
                routeLine(page)
                    .padding(.horizontal, PPSpace.base)
                    .padding(.vertical, referenceLayout ? PPSpace.xs : 0)

                if referenceLayout {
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
                    .padding(.horizontal, PPSpace.base)
                    .padding(.vertical, PPSpace.sm)
                    .background(Color.ppWarmPorcelain.opacity(0.48))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                GeometryReader { bounds in
                    ZStack(alignment: .topLeading) {
                        Color.clear
                            .onAppear { width = bounds.size.width }
                            .onChange(of: bounds.size.width) { width = $0 }

                        if referenceLayout {
                            HomePetHeroHeaderWave()
                                .fill(LinearGradient(
                                    colors: [
                                        Color.ppSoftRose.opacity(0.52),
                                        Color.ppSoftRose.opacity(0.12),
                                        Color.ppSurfaceElevated.opacity(0)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ))
                                .frame(height: 150)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
                }
            }
            .onDisappear { onInteractionChanged(false) }
        } else {
            HomeHeroV2Skeleton(height: 160)
                .redacted(reason: .placeholder)
                .accessibilityHidden(true)
        }
    }

    private var scopeHeader: some View {
        HStack(alignment: .center, spacing: PPSpace.sm) {
            Text(verbatim: scopeDetail)
                .font(HomeFont.medium(15))
                .foregroundStyle(Color.ppTextSecondary)
                .multilineTextAlignment(.trailing)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: PPSpace.md)
            Image(systemName: "pawprint.fill")
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(Color.ppPrimary.opacity(0.24))
                .accessibilityHidden(true)
        }
        .frame(minHeight: 38)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("home.hero.reference.scope")
    }

    private func petProfileSpread(_ page: HomeHeroPage) -> some View {
        let available = width > 0 ? width : 340
        let side = min(sizeClass == .regular ? 250 : 148, max(108, available * 0.40))
        return HStack(alignment: .center, spacing: PPSpace.md) {
            VStack(alignment: .leading, spacing: PPSpace.sm) {
                Text(verbatim: page.title)
                    .font(HomeFont.bold(sizeClass == .regular ? 34 : 27))
                    .foregroundStyle(Color.ppTextPrimary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)

                if !page.subtitle.isEmpty {
                    Text(verbatim: page.subtitle)
                        .font(HomeFont.regular(sizeClass == .regular ? 19 : 15))
                        .foregroundStyle(contrast == .increased ? Color.ppTextPrimary : Color.ppTextSecondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)

            if showsArtwork {
                ZStack(alignment: .center) {
                    HomeRemoteImage(
                        urlString: page.imageURL,
                        placeholder: UIImage(systemName: "pawprint.fill"),
                        contentMode: .scaleAspectFill,
                        cacheKey: page.id,
                        displaySize: CGSize(width: side, height: side)
                    )
                    .frame(width: side, height: side)
                    .clipShape(HomePetPortraitBlob())
                    .overlay {
                        HomePetPortraitBlob().stroke(Color.ppSurface.opacity(0.92), lineWidth: 2)
                    }

                    Circle()
                        .trim(from: 0.61, to: 0.88)
                        .stroke(Color.ppAccentText, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .frame(width: side + 12, height: side + 12)
                        .rotationEffect(.degrees(-12))
                        .offset(x: -2, y: -4)
                        .accessibilityHidden(true)
                }
                .frame(width: side + 8, height: side + 8)
                .modifier(HomeIndexArrival(direction: direction, isRTL: layoutDirection == .rightToLeft))
                .id(page.presentationID)
                .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("home.hero.reference.petSpread")
    }

    private func pageIndex(active: HomeHeroPage) -> some View {
        HStack(alignment: .bottom, spacing: referenceLayout ? PPSpace.lg : PPSpace.sm) {
            ForEach(Array(pages.enumerated()), id: \.element.id) { index, page in
                let selected = active.id == page.id
                let title = page.kind == .pet
                    ? HomeModelAdapter.localized("home_index_page_companion", fallback: "Companion")
                    : HomeModelAdapter.localized("home_index_page_shop", fallback: "Shop")
                Button { onSelect(index) } label: {
                    Text(verbatim: title)
                        .font(HomeFont.semiBold(16))
                        .foregroundStyle(selected ? Color.ppTextPrimary : Color.ppTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                        .overlay(alignment: .bottomLeading) {
                            if selected {
                                Capsule().fill(Color.ppAccentText)
                                    .frame(width: referenceLayout ? 28 : 23, height: contrast == .increased ? 3 : (referenceLayout ? 3 : 2))
                                    .accessibilityHidden(true)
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
                .font(HomeFont.semiBold(18))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Image(systemName: "arrow.forward")
                .font(.footnote.weight(.semibold))
                .accessibilityHidden(true)
        }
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
                .foregroundStyle(Color.ppAccentText)
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(HomeCardPressStyle())
            .accessibilityLabel(Text(verbatim: primaryTitle(page)))
            .accessibilityIdentifier("home.hero.primaryAction")
            if let title = secondaryTitle(page) {
                HomeIndexMoreMenu(title: title, action: { onSecondary(page) },
                                  onInteractionChanged: onInteractionChanged)
                    .frame(width: 44, height: 44)
            }
        }
        .padding(.vertical, PPSpace.xxs)
        .id(page.presentationID)
    }
}

/// UIKit exposes when a menu opens and closes, so the store can pause its seven-second timer
/// for the entire selection, including time spent reading the action.
@available(iOS 15.0, *)
private struct HomeIndexMoreMenu: UIViewRepresentable {
    let title: String
    let action: () -> Void
    let onInteractionChanged: (Bool) -> Void

    func makeUIView(context: Context) -> MenuButton {
        let button = MenuButton(type: .system)
        button.showsMenuAsPrimaryAction = true
        button.setImage(UIImage(systemName: "ellipsis"), for: .normal)
        button.setPreferredSymbolConfiguration(
            UIImage.SymbolConfiguration(textStyle: .body, scale: .medium), forImageIn: .normal
        )
        button.tintColor = .ppTextPrimary
        button.accessibilityIdentifier = "home.hero.secondaryAction"
        return button
    }

    func updateUIView(_ button: MenuButton, context: Context) {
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

private struct HomePetHeroHeaderWave: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: .zero)
        path.addLine(to: CGPoint(x: rect.width * 0.72, y: 0))
        path.addCurve(
            to: CGPoint(x: rect.width * 0.38, y: rect.height * 0.62),
            control1: CGPoint(x: rect.width * 0.58, y: rect.height * 0.02),
            control2: CGPoint(x: rect.width * 0.52, y: rect.height * 0.74)
        )
        path.addCurve(
            to: CGPoint(x: 0, y: rect.height * 0.48),
            control1: CGPoint(x: rect.width * 0.20, y: rect.height * 0.50),
            control2: CGPoint(x: rect.width * 0.12, y: rect.height * 0.34)
        )
        path.closeSubpath()
        return path
    }
}

private struct HomePetPortraitBlob: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.width * 0.20, y: rect.height * 0.10))
        path.addCurve(
            to: CGPoint(x: rect.width * 0.82, y: rect.height * 0.12),
            control1: CGPoint(x: rect.width * 0.38, y: rect.height * -0.02),
            control2: CGPoint(x: rect.width * 0.72, y: rect.height * 0.00)
        )
        path.addCurve(
            to: CGPoint(x: rect.width * 0.94, y: rect.height * 0.72),
            control1: CGPoint(x: rect.width * 1.02, y: rect.height * 0.28),
            control2: CGPoint(x: rect.width * 1.00, y: rect.height * 0.56)
        )
        path.addCurve(
            to: CGPoint(x: rect.width * 0.26, y: rect.height * 0.94),
            control1: CGPoint(x: rect.width * 0.80, y: rect.height * 1.02),
            control2: CGPoint(x: rect.width * 0.44, y: rect.height * 1.02)
        )
        path.addCurve(
            to: CGPoint(x: rect.width * 0.06, y: rect.height * 0.36),
            control1: CGPoint(x: rect.width * 0.04, y: rect.height * 0.78),
            control2: CGPoint(x: rect.width * -0.02, y: rect.height * 0.52)
        )
        path.addCurve(
            to: CGPoint(x: rect.width * 0.20, y: rect.height * 0.10),
            control1: CGPoint(x: rect.width * 0.10, y: rect.height * 0.18),
            control2: CGPoint(x: rect.width * 0.12, y: rect.height * 0.08)
        )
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
