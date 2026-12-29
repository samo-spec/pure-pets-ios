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
    var compactDoha = false
    var dohaMotionAllowed = false
    var shoppingHeadline: String? = nil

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

    /// The text lane pages independently of the animal illustration. Both the
    /// gesture and the visible tabs drive Home's existing, pausable selection.
    private func referenceBody(_ page: HomeHeroPage) -> some View {
        VStack(alignment: .leading, spacing: PPSpace.xs) {
            if compactDoha && typeSize < .xxLarge && width >= 370 {
                HStack(spacing: PPSpace.sm) {
                    if pages.count > 1 { pageIndex(active: page) }
                    dohaRoute(page)
                    dohaMore(page)
                }
            } else {
                HStack(spacing: PPSpace.xs) {
                    if pages.count > 1 { pageIndex(active: page) }
                    dohaMore(page)
                }
                if !compactDoha {
                    ZStack(alignment: .leading) {
                        // Reserve the taller page so a timer tick cannot move the feed.
                        ForEach(pages) { candidate in
                            dohaHeadline(candidate).hidden().accessibilityHidden(true)
                        }
                        dohaHeadline(page)
                            .modifier(HomeIndexArrival(direction: dohaMotionAllowed ? direction : 0,
                                                       isRTL: layoutDirection == .rightToLeft))
                            .id(page.presentationID)
                            .transition(.identity)
                    }
                    .accessibilityIdentifier(page.kind == .pet
                        ? "home.hero.reference.petSpread" : "home.hero.reference.marketplaceSpread")
                }
                dohaRoute(page)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .modifier(HomeHeroV2PagingGestureModifier(
            isEnabled: pages.count > 1, selectedIndex: selectedIndex,
            pageCount: pages.count, layoutDirection: layoutDirection,
            onSelect: onSelect, onAdvance: onAdvance,
            onInteractionChanged: onInteractionChanged
        ))
        .accessibilityElement(children: .contain)
    }

    private func dohaHeadline(_ page: HomeHeroPage) -> some View {
        let title = page.kind == .marketplace ? shoppingHeadline ?? page.title : page.title
        return VStack(alignment: .leading, spacing: PPSpace.xxs) {
            Text(verbatim: title)
                .font(HomeFont.bold(sizeClass == .regular ? 29 : 22))
                .foregroundStyle(Color.ppTextPrimary)
                .accessibilityAddTraits(.isHeader)
            if page.kind != .marketplace && !page.subtitle.isEmpty {
                Text(verbatim: page.subtitle)
                    .font(HomeFont.medium(14))
                    .foregroundStyle(Color.ppTextPrimary)
            }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func dohaRoute(_ page: HomeHeroPage) -> some View {
        Button { onPrimary(page) } label: {
            ZStack(alignment: .leading) {
                ForEach(pages) { alternate in
                    routeLabel(alternate).hidden().accessibilityHidden(true)
                }
                routeLabel(page)
            }
            .foregroundStyle(compactDoha ? Color.ppAccentText : Color.white)
            .padding(.horizontal, compactDoha ? 0 : 13)
            .padding(.vertical, PPSpace.sm)
            .frame(minHeight: 46)
            .background(compactDoha ? Color.clear : Color.ppPrimary,
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(HomeCardPressStyle())
        .accessibilityLabel(Text(verbatim: primaryTitle(page)))
        .accessibilityHint(Text(verbatim: page.subtitle))
        .accessibilityIdentifier(compactDoha ? "home.hero.pageAction" : "home.hero.primaryAction")
        .id(page.presentationID)
    }

    @ViewBuilder private func dohaMore(_ page: HomeHeroPage) -> some View {
        if let title = secondaryTitle(page) {
            HomeIndexMoreMenu(title: title, tintColor: .ppTextPrimary,
                              action: { onSecondary(page) },
                              onInteractionChanged: onInteractionChanged)
                .frame(width: 44, height: 44)
                .background(Color.ppSurfaceElevated, in: Circle())
                .id(page.presentationID)
        }
    }

    private func pageIndex(active: HomeHeroPage) -> some View {
        let available = width > 0 ? width : 340
        let tabSpacing: CGFloat = referenceLayout && available >= 250 ? PPSpace.md : PPSpace.sm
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
