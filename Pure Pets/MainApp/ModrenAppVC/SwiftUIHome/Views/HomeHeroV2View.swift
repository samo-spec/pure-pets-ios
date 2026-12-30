import SwiftUI
import UIKit

// MARK: - Home Hero V2
//
// V1 remains preserved behind `PPHomeHeroFlags.UseHeroV2`. V2 re-composes the
// same page, artwork, and action contracts as a quiet companion introduction.
// Copy and animals share the first reading line; category browsing is separate.

/// Mirrors `homeHeroShowsSelectedMainKindArtwork` in V1: the marketplace hero
/// presents the selected main-kind portrait instead of the generic shop scene.
private let homeHeroV2ShowsSelectedMainKindArtwork = true

private enum HomeHeroV2Metrics {
    /// The reference hero is edge-to-edge; the living plate supplies the visual
    /// boundary instead of an additional horizontal card inset.
    static let outerInset: CGFloat = 0
    static let referenceStageHeight: CGFloat = 246
    static let stageHeight: CGFloat = 216
    static let dockHeight: CGFloat = 78
    static let height: CGFloat = 294
    static let maximumHeight: CGFloat = 326
    static let accessibilityPlateHeight: CGFloat = 184

    static let cardRadius: CGFloat = 0
    static let cardContentInset: CGFloat = PPSpace.base
    static let copyLeadingInset: CGFloat = PPSpace.xl
    /// Top anchor inset for the leading strings group, anchoring the eyebrow
    /// safely and cleanly below the hero card's top rounded border.
    static let copyTopInset: CGFloat = 18
    /// Vertical spacing rhythm within the leading strings group.
    static let copyEyebrowToTitleSpacing: CGFloat = 6
    static let copyTitleToSubtitleSpacing: CGFloat = 4
    static let copySubtitleToPrimarySpacing: CGFloat = 10
    static let copyPrimaryToSecondarySpacing: CGFloat = 6
    static let contentGap: CGFloat = PPSpace.sm
    static let copyWidthRatio: CGFloat = 0.45
    static let minimumCopyWidth: CGFloat = 150

    /// `PPHomeHeroLivingBlobShape` draws at 0.94 of its frame. The reference
    /// composition intentionally lets the plate travel beyond the physical
    /// leading/trailing edge while keeping the artwork fully inside the arc.
    static let blobInkRatio: CGFloat = 0.94
    static let plateInk: CGFloat = 226
    /// The living plate reads as a lens rather than a ball: its height is 15%
    /// shorter than its width. Only the membrane, halo, and their shared centre
    /// change — `plateInk` and `artworkSide` stay exactly as they were, so the
    /// category portrait keeps its established size and position.
    static let plateHeightRatio: CGFloat = 0.85
    static let artworkSide: CGFloat = 180
    static let artworkVerticalShift: CGFloat = 3
    /// A pet/category mismatch gives the category illustration and its living
    /// plate enough visual height to reach the subtitle without changing layout.
    static let petCategoryMismatchArtworkScale: CGFloat = 1.34
    static let petCategoryMismatchArtworkMaxSide: CGFloat = 128

    static func petCategoryMismatchScale(for side: CGFloat) -> CGFloat {
        min(
            petCategoryMismatchArtworkScale,
            max(1, petCategoryMismatchArtworkMaxSide / max(side, 1))
        )
    }
    /// Visual plate touches and sticks to the screen edge.
    static let plateHorizontalOverflow: CGFloat = 24
    static let maximumPlateOverflowRatio: CGFloat = 0.10
    static let skeletonPlateInk: CGFloat = 156
    /// Keeps the V2 liquid form branded without letting the primary hue compete
    /// with the category portrait or the full-strength primary CTA.
    static let blobAccentOpacity: Double = 0.72
    /// Vertical offset to position the living plate and category artwork stage
    /// as one unified group comfortably down inside the hero card.
    static let plateArtworkGroupVerticalOffset: CGFloat = 18

    /// Quiet edge affordance for horizontal paging.
    static let gripWidth: CGFloat = 14
    static let gripHeight: CGFloat = 42
    static let gripEdgeInset: CGFloat = PPSpace.sm
    static let gripBarWidth: CGFloat = 1.5
    static let gripBarHeight: CGFloat = 11
    static let gripBarSpacing: CGFloat = 2

    static let primaryHeight: CGFloat = 44
    static let primaryRadius: CGFloat = 14
    static let primaryHorizontalPadding: CGFloat = PPSpace.base
    static let primaryContentSpacing: CGFloat = PPSpace.sm

    static let secondaryHorizontalPadding: CGFloat = PPSpace.sm
    static let secondaryVerticalPadding: CGFloat = PPSpace.sm

    static let eyebrowSize: CGFloat = 10.5
    static let titleSize: CGFloat = 23
    static let primaryLabelSize: CGFloat = 14
    static let secondaryLabelSize: CGFloat = 12.5
}

@available(iOS 15.0, *)
private enum HomeHeroSpeciesDockMetrics {
    static func height(for dynamicTypeSize: DynamicTypeSize) -> CGFloat {
        if dynamicTypeSize >= .accessibility3 { return 216 }
        if dynamicTypeSize.isAccessibilitySize { return 160 }
        if dynamicTypeSize >= .xxLarge { return 96 }
        return HomeHeroV2Metrics.dockHeight
    }


}

@available(iOS 15.0, *)
private struct HeroCopyHeightPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        let next = nextValue()
        if next > 0 { value = next }
    }
}

@available(iOS 15.0, *)
struct HomeHeroV2View: View {
    let pages: [HomeHeroPage]
    let selectedIndex: Int
    var categories: [HomeCategoryModel] = []
    var selectedCategoryID: Int? = nil
    var petCategoryAccent: UIColor? = nil
    var expandsCategoryArtworkForPetMismatch = false
    var discloseCampaign = false
    var promotionMotionDirection: Int = 0
    var onAdvance: ((Int) -> Void)? = nil
    let onSelect: (Int) -> Void
    let onPrimaryAction: () -> Void
    let onSecondaryAction: () -> Void
    let onInteractionChanged: (Bool) -> Void
    var onSelectCategory: ((HomeCategoryModel?) -> Void)? = nil
    var embeddedInCompanionSurface = false
    var onCompanionSignal: ((HomeHeroPage) -> Void)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.homeVerticalScrollActive) private var verticalScrollActive
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.layoutDirection) private var layoutDirection

    private var selectedPage: HomeHeroPage? {
        guard pages.indices.contains(selectedIndex) else { return nil }
        return pages[selectedIndex]
    }

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private var isRightToLeft: Bool { layoutDirection == .rightToLeft }
    private var allowsPaging: Bool { pages.count > 1 }
    // SOV12: companion and marketplace are two views of one stable surface.
    // Campaign carousels retain their existing disclosure and layout.
    private var usesStableContextLayout: Bool {
        !discloseCampaign && !pages.isEmpty &&
            pages.allSatisfy { $0.kind == .pet || $0.kind == .marketplace }
    }

    // Temporary presentation-only switch. Keep the signal model and routes
    // intact, but omit the Smart Bill from BOTH live and measured context pages.
    private var showsContextSmartBill: Bool { false }

    private var hasContextSignal: Bool {
        showsContextSmartBill && onCompanionSignal != nil &&
            pages.contains { $0.kind == .pet && $0.companionSignal != nil }
    }
    // One compact inset governs the context card perimeter and Smart Bill gap.
    private var contextCardInset: CGFloat { PPSpace.md }

    private func showsContextSignal(_ page: HomeHeroPage) -> Bool {
        hasContextSignal && page.kind == .pet && page.companionSignal != nil
    }

    @State private var availableWidth: CGFloat = 0
    // Owned above the page-identity boundary so the expansion can animate even
    // when a category change replaces the marketplace page's presentation ID.
    @State private var petMismatchArtworkExpansionProgress: CGFloat? = nil

    private var resolvedPetMismatchArtworkExpansionProgress: CGFloat {
        petMismatchArtworkExpansionProgress
            ?? (expandsCategoryArtworkForPetMismatch ? 1 : 0)
    }

    private var usesStackedLayout: Bool {
        dynamicTypeSize.isAccessibilitySize || (availableWidth > 0 && availableWidth < 280)
    }

    private var artworkSide: CGFloat {
        let contentWidth = max(280, availableWidth) - (usesStableContextLayout ? contextCardInset : PPSpace.base) * 2
        if usesStableContextLayout {
            let cap: CGFloat = horizontalSizeClass == .regular ? 132 : 96
            return min(cap, max(80, contentWidth * 0.29))
        }
        let cap: CGFloat = horizontalSizeClass == .regular ? 164 : 128
        return min(cap, max(100, contentWidth * 0.34))
    }

    private var paletteTraits: UITraitCollection {
        UITraitCollection(userInterfaceStyle: colorScheme == .dark ? .dark : .light)
    }

    private func sourceAccent(_ page: HomeHeroPage) -> UIColor {
        // The hero owns its category identity independently of the optional
        // whole-app accent preference. Campaigns retain their authored color.
        let category = (page.kind == .marketplace || page.kind == .pet)
            ? categories.first { HomeModelAdapter.mainKindID($0.raw) == selectedCategoryID }
            : nil
        return HomeHeroV2Palette.sourceAccent(
            category?.accent ?? UIColor(Color(hex: page.accentHex)),
            traits: paletteTraits
        )
    }

    var body: some View {
        Group {
            if let page = selectedPage {
                hero(page)
            } else {
                HomeHeroV2Skeleton(height: 160)
                    .redacted(reason: .placeholder)
                    .accessibilityHidden(true)
            }
        }
        .background {
            GeometryReader { geometry in
                Color.clear
                    .onAppear { availableWidth = geometry.size.width }
                    .onChange(of: geometry.size.width) { width in availableWidth = width }
            }
        }
        .padding(.horizontal, embeddedInCompanionSurface ? 0 : HomeVisualTokens.contentHorizontalMargin)
        .accessibilityElement(children: .contain)
        .onAppear {
            if petMismatchArtworkExpansionProgress == nil {
                petMismatchArtworkExpansionProgress = expandsCategoryArtworkForPetMismatch ? 1 : 0
            }
        }
        .onChange(of: expandsCategoryArtworkForPetMismatch) { expanded in
            setPetMismatchArtworkExpansion(expanded ? 1 : 0, animated: !reduceMotion && !verticalScrollActive)
        }
        .onChange(of: verticalScrollActive) { isActive in
            if isActive {
                setPetMismatchArtworkExpansion(expandsCategoryArtworkForPetMismatch ? 1 : 0, animated: false)
            }
        }
        .onChange(of: reduceMotion) { isEnabled in
            if isEnabled {
                setPetMismatchArtworkExpansion(expandsCategoryArtworkForPetMismatch ? 1 : 0, animated: false)
            }
        }
        .onDisappear { onInteractionChanged(false) }
    }

    private func setPetMismatchArtworkExpansion(_ progress: CGFloat, animated: Bool) {
        guard petMismatchArtworkExpansionProgress != nil else {
            petMismatchArtworkExpansionProgress = progress
            return
        }
        guard animated else {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                petMismatchArtworkExpansionProgress = progress
            }
            return
        }
        withAnimation(.spring(response: 0.34, dampingFraction: 0.90)) {
            petMismatchArtworkExpansionProgress = progress
        }
    }

    /// Keep the page envelope independent of the selected index. Only the
    /// selected page creates artwork, live image requests and real controls.
    private func hero(_ page: HomeHeroPage) -> some View {
        let pageContent = VStack(alignment: .leading, spacing: page.kind == .pet ? PPSpace.xs : PPSpace.sm) {
            if usesStableContextLayout {
                contextPage(page, measuring: false)
            } else if usesStackedLayout {
                VStack(alignment: .leading, spacing: PPSpace.sm) {
                    heroCopy(page)
                    heroActions(page)
                }
            } else {
                HStack(alignment: .center, spacing: PPSpace.md) {
                    VStack(alignment: .leading, spacing: PPSpace.sm) {
                        heroCopy(page)
                        heroActions(page)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .layoutPriority(1)
                    artwork(page)
                }
            }
            if !usesStableContextLayout, page.kind == .pet, let signal = page.companionSignal, let onCompanionSignal {
                companionSignalRow(signal) { onCompanionSignal(page) }
            }
        }

        return VStack(alignment: .leading, spacing: usesStableContextLayout ? PPSpace.xs : PPSpace.sm) {
            if usesStableContextLayout {
                // A fixed top-leading rail stays still while carousel pages move.
                if allowsPaging {
                    PPHomePageControl(count: pages.count, selectedIndex: selectedIndex)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                // Text-only sizing supplies the entire shared page envelope.
                // The active page consumes the envelope instead of leaving a
                // permanently empty signal strip on marketplace pages.
                ZStack { contextStageSizing }
                    .overlay(alignment: .topLeading) {
                        ZStack(alignment: .topLeading) {
                            pageContent
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                                .id(page.presentationID)
                                .transition(allowsPaging && onAdvance != nil ? promotionPageTransition : .opacity)
                        }
                        .clipped()
                    }
            } else {
                ZStack(alignment: .leading) {
                    if allowsPaging && onAdvance != nil {
                        ZStack(alignment: .leading) {
                            pageContent
                                .id(page.presentationID)
                                .transition(promotionPageTransition)
                        }
                        .clipped()
                    } else {
                        pageContent
                            .id(page.presentationID)
                            .transition(.opacity)
                    }
                }
                if allowsPaging {
                    PPHomePageControl(count: pages.count, selectedIndex: selectedIndex)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(.horizontal, usesStableContextLayout ? contextCardInset : PPSpace.base)
        .padding(.vertical, usesStableContextLayout ? contextCardInset : PPSpace.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            if page.kind == .marketplace || page.kind == .pet {
                HomeHeroPorcelainSurface(
                    shape: heroShape,
                    petCategoryAccent: petCategoryAccent
                )
            } else {
                heroShape.fill(Color.ppSurfaceElevated)
                    .overlay { heroShape.fill(Color(uiColor: sourceAccent(page)).opacity(colorScheme == .dark ? 0.10 : 0.045)) }
            }
        }
        .overlay {
            if page.kind != .marketplace && page.kind != .pet {
                // Preserve the existing perimeter for every other page kind.
                heroShape.strokeBorder(
                    contrast == .increased ? Color.ppTextPrimary : Color(uiColor: sourceAccent(page)).opacity(colorScheme == .dark ? 0.065 : 0.045),
                    lineWidth: contrast == .increased ? 1.5 : 0.5
                )
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .animation(reduceMotion || verticalScrollActive || (discloseCampaign && promotionMotionDirection == 0)
                   ? nil : .easeOut(duration: onAdvance != nil && promotionMotionDirection != 0 ? 0.28 : 0.22), value: page.presentationID)
        .animation(reduceMotion || verticalScrollActive || discloseCampaign ? nil : .easeOut(duration: 0.22), value: selectedCategoryID)
        .modifier(HomeHeroV2PagingGestureModifier(
            isEnabled: allowsPaging,
            selectedIndex: selectedIndex,
            pageCount: pages.count,
            layoutDirection: layoutDirection,
            onSelect: onSelect,
            onAdvance: onAdvance,
            onInteractionChanged: onInteractionChanged
        ))
        .modifier(HomeHeroV2PagingAccessibilityModifier(
            isEnabled: allowsPaging,
            selectedIndex: selectedIndex,
            pageCount: pages.count,
            onSelect: onSelect,
            onAdvance: onAdvance
        ))
    }

    // Text-only envelope: exact intrinsic copy and CTA label measurements,
    // no hidden menus, buttons, image requests, or animated artwork.
    private var contextStageSizing: some View {
        ZStack(alignment: .leading) {
            ForEach(pages) { page in
                contextPage(page, measuring: true)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .hidden()
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private var artworkPlaceholder: some View {
        Color.clear.frame(width: artworkSide, height: artworkSide)
    }

    // Compact field guide: artwork and the entire narrative/action stack
    // share one stage. The optional Smart Bill retains its own fixed gap.
    private func contextPage(_ page: HomeHeroPage, measuring: Bool) -> some View {
        VStack(alignment: .leading, spacing: contextCardInset) {
            contextStage(page, measuring: measuring)
                .fixedSize(horizontal: false, vertical: true)
            if showsContextSignal(page) {
                contextFooter(page, measuring: measuring)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func contextStage(_ page: HomeHeroPage, measuring: Bool) -> some View {
        if usesStackedLayout {
            contextCopyAndActions(page, measuring: measuring)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(alignment: .center, spacing: PPSpace.sm) {
                contextCopyAndActions(page, measuring: measuring)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .layoutPriority(1)
                Group {
                    if measuring {
                        artworkPlaceholder
                    } else {
                        artwork(page)
                            .frame(width: artworkSide, height: artworkSide)
                    }
                }
                .frame(width: artworkSide)
            }
        }
    }

    private func contextCopyAndActions(_ page: HomeHeroPage, measuring: Bool) -> some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            heroCopy(page, measuring: measuring)
            if measuring {
                HStack(alignment: .center, spacing: PPSpace.xs) {
                    primaryActionLabel(page)
                        .layoutPriority(1)
                    contextActionSeparation(page)
                    secondaryControl(page, measuring: true)
                }
            } else {
                heroActions(page)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func contextFooter(_ page: HomeHeroPage, measuring: Bool) -> some View {
        // Real companion intelligence occupies its own lane; no fake signal,
        // duplicate destination, or invisible hit target on marketplace pages.
        if hasContextSignal, page.kind == .pet, let signal = page.companionSignal {
            if measuring {
                companionSignalContent(signal, measuring: true)
            } else if let onCompanionSignal {
                companionSignalRow(signal) { onCompanionSignal(page) }
            }
        }
    }

    /// A short directional arrival and fading departure preserve the card's
    /// surface, keep rapid reversals coherent, and never move the vertical feed.
    private var promotionPageTransition: AnyTransition {
        guard !reduceMotion else { return .identity }
        guard onAdvance != nil, allowsPaging, promotionMotionDirection != 0 else {
            return .opacity
        }
        let sign = HomePromotionPaging.physicalSign(
            direction: promotionMotionDirection, isRTL: isRightToLeft
        )
        return .asymmetric(
            insertion: .offset(x: CGFloat(sign) * 48).combined(with: .opacity),
            removal: .opacity
        )
    }

    private var heroShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: HomeVisualTokens.cardCorner, style: .continuous)
    }

    private func artwork(_ page: HomeHeroPage) -> some View {
        HomeHeroV2PageArtwork(
            page: page,
            accent: sourceAccent(page),
            side: artworkSide,
            categoryArtworkExpansionProgress: page.kind == .marketplace
                ? resolvedPetMismatchArtworkExpansionProgress : 0,
            onOpen: onPrimaryAction
        )
    }

    private func companionSignalRow(_ signal: HomeCompanionSignal, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            companionSignalContent(signal, measuring: false)
        }
        .buttonStyle(HomeHeroV2PressStyle(reduceMotion: reduceMotion))
        .accessibilityElement(children: .combine)
    }

    private func companionSignalContent(_ signal: HomeCompanionSignal, measuring: Bool) -> some View {
            HStack(spacing: PPSpace.sm) {
                if measuring {
                    Color.clear.frame(width: signal.card?.viewModel.imageURL?.isEmpty == false && !dynamicTypeSize.isAccessibilitySize ? 38 : 36,
                                      height: signal.card?.viewModel.imageURL?.isEmpty == false && !dynamicTypeSize.isAccessibilitySize ? 38 : 36)
                } else if let imageURL = signal.card?.viewModel.imageURL, !imageURL.isEmpty, !dynamicTypeSize.isAccessibilitySize {
                    HomeRemoteImage(urlString: imageURL, placeholder: signal.card?.viewModel.placeholder,
                                    contentMode: .scaleAspectFit, displaySize: CGSize(width: 38, height: 38))
                        .frame(width: 38, height: 38)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                } else {
                    Image(systemName: signal.symbol)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Color.ppAccentText)
                        .frame(width: 36, height: 36)
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(signal.title)
                        .font(HomeFont.bold(11))
                        .foregroundStyle(Color.ppAccentText)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(signal.detail)
                        .font(HomeFont.medium(13))
                        .foregroundStyle(Color.homeTextPrimary)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.forward")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.homeTextSecondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, PPSpace.sm)
            .padding(.vertical, usesStableContextLayout ? PPSpace.xxs : PPSpace.xs + PPSpace.xxs)
            .frame(minHeight: HomeVisualTokens.minimumTouchTarget)
            .background(Color.ppSoftRose.opacity(reduceTransparency || contrast == .increased ? 1 : 0.42),
                        in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .contentShape(Rectangle())
    }

    private func heroCopy(_ page: HomeHeroPage) -> some View {
        heroCopy(page, measuring: false)
    }

    private func heroCopy(_ page: HomeHeroPage, measuring: Bool) -> some View {
        VStack(alignment: .leading, spacing: PPSpace.xs + PPSpace.xxs) {
            if discloseCampaign { PPHomeDisclosureChip() }
            HStack(alignment: .top, spacing: PPSpace.xs) {
                VStack(alignment: .leading, spacing: usesStableContextLayout ? PPSpace.xs : PPSpace.xs + PPSpace.xxs) {
                    Text(page.title)
                        .font(HomeFont.bold(horizontalSizeClass == .regular ? 24 : (usesStableContextLayout ? 22 : 20)))
                        .foregroundStyle(Color.homeTextPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    if !page.subtitle.isEmpty {
                        Text(page.subtitle)
                            .font(HomeFont.regular(14))
                            .foregroundStyle(Color.homeTextSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .multilineTextAlignment(.leading)
    }

    private func primaryActionLabel(_ page: HomeHeroPage) -> some View {
        HStack(spacing: PPSpace.xs) {
            Text(page.primaryTitle)
                .font(HomeFont.medium(14))
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : (usesStableContextLayout ? 2 : 1))
                .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 1.0 : 0.85)
                .fixedSize(horizontal: false, vertical: true)
            Image(systemName: "chevron.forward")
                .font(.system(size: 11, weight: .semibold))
                .accessibilityHidden(true)
        }
        .foregroundStyle(Color.ppAccentText)
        .padding(.horizontal, PPSpace.md)
        .frame(minHeight: HomeVisualTokens.minimumTouchTarget)
        .background(Color.ppSoftRose, in: RoundedRectangle(
            cornerRadius: HomeVisualTokens.primaryActionCorner, style: .continuous
        ))
    }

    @ViewBuilder
    private func secondaryControl(_ page: HomeHeroPage, measuring: Bool) -> some View {
        if let secondaryTitle = page.secondaryTitle,
           !secondaryTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if measuring {
                Color.clear.frame(width: 44, height: 44)
            } else {
                Menu {
                    Button(secondaryTitle, action: onSecondaryAction)
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 16, weight: usesStableContextLayout ? .semibold : .medium))
                        .foregroundStyle(usesStableContextLayout ? Color.homeTextSecondary : Color.homeTextPrimary)
                        .frame(width: 30, height: 30)
                        .background(Color.ppSoftRose.opacity(usesStableContextLayout ? 0.5 : 0), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(secondaryTitle)
                .accessibilityIdentifier("home.hero.secondaryAction")
            }
        }
    }

    // Keep the CTA's label and chevron together; only the space between
    // actions may expand. Measurement and live rows use the same policy.
    @ViewBuilder
    private func contextActionSeparation(_ page: HomeHeroPage) -> some View {
        if usesStableContextLayout {
            Spacer(minLength: 0)
        }
    }

    private func heroActions(_ page: HomeHeroPage) -> some View {
        HStack(alignment: .center, spacing: PPSpace.xs) {
            Button(action: onPrimaryAction) {
                primaryActionLabel(page)
            }
            .buttonStyle(HomeHeroV2PressStyle(reduceMotion: reduceMotion))
            .accessibilityHint(HomeModelAdapter.localized(
                "home_pulse_opens_destination_a11y", fallback: "Opens this destination"
            ))
            .layoutPriority(usesStableContextLayout ? 1 : 0)
            contextActionSeparation(page)
            secondaryControl(page, measuring: false)
        }
    }

}

/// Both Home compositions use the same living plate, species artwork treatment and pet-photo mask.
@available(iOS 15.0, *)
struct HomeHeroV2PageArtwork: View {
    let page: HomeHeroPage
    let accent: UIColor
    let side: CGFloat
    var category: HomeCategoryModel? = nil
    var categoryArtworkExpansionProgress: CGFloat = 0
    /// Opt-in treatment for the OFF reference hero only. All shared callers retain
    /// the original living plate unless they explicitly request the photo stack.
    var usesOffHeroPhotoStack: Bool = false
    let onOpen: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var categoryArtworkScale: CGFloat {
        let progress = min(max(categoryArtworkExpansionProgress, 0), 1)
        let target = HomeHeroV2Metrics.petCategoryMismatchScale(for: side)
        return 1 + ((target - 1) * progress)
    }

    var body: some View {
        if page.kind == .pet, let imageURL = normalizedHeroImageURL(page.imageURL) {
            Button(action: onOpen) {
                HomeCompanionPortrait(urlString: imageURL, accent: Color(uiColor: accent), side: side)
            }
            .buttonStyle(HomeHeroV2PressStyle(reduceMotion: reduceMotion))
            .accessibilityHidden(true)
        } else {
            HomeHeroV2Artwork(asset: heroArtworkAsset(for: page), accent: Color(uiColor: accent), side: side)
                .frame(width: side, height: side)
                .background {
                    if !usesOffHeroPhotoStack {
                        HomeHeroV2LivingPlate(accent: accent)
                    }
                }
                // One compositor transform keeps the illustration and its plate
                // visually attached while the top edge stays anchored.
                .scaleEffect(categoryArtworkScale, anchor: .top)
                .frame(width: side, height: side, alignment: .top)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private func heroArtworkAsset(
        for page: HomeHeroPage
    ) -> HomeHeroV2ArtworkAsset {
        switch page.kind {
        case .pet:
            if let imageURL = normalizedHeroImageURL(page.imageURL) {
                return HomeHeroV2ArtworkAsset(
                    remoteImageURL: imageURL
                )
            }
            return HomeHeroV2ArtworkAsset(
                animationName: "Profile.lottie",
                loadsFromFirebase: true
            )
        case .reminder:
            return HomeHeroV2ArtworkAsset(
                animationName: "Caretiming",
                loadsFromFirebase: true
            )
        case .promotion:
            let remoteURL = normalizedHeroImageURL(page.imageURL)
            return HomeHeroV2ArtworkAsset(
                animationName: remoteURL == nil ? "HomePromotionSpark" : nil,
                remoteImageURL: remoteURL
            )
        case .marketplace:
            let allKindsHeroImageURL = "https://firebasestorage.googleapis.com/v0/b/pure-pets-49199.firebasestorage.app/o/AppData%2FMainCategories%2FallkindsHeroImage.png?alt=media&token=91308ed0-acbb-465e-b53a-14432f5073e0"
            let selectedCategoryID: Int?
            if case let .openMarketplace(mainKind) = page.action,
               let mainKind {
                selectedCategoryID = HomeModelAdapter.mainKindID(mainKind)
            } else {
                selectedCategoryID = nil
            }
            // The legacy page can carry the all-animals URL when a species has no image.
            // A known species keeps its own local artwork or symbol through that fallback.
            let resolvedImageURL: String?
            if let category {
                resolvedImageURL = normalizedHeroImageURL(category.heroImageURL) ?? normalizedHeroImageURL(category.imageURL)
            } else {
                resolvedImageURL = normalizedHeroImageURL(page.imageURL) ?? (selectedCategoryID == nil ? allKindsHeroImageURL : nil)
            }
            let hasSelectedCategory = selectedCategoryID != nil
            let hasPageArtwork = page.localImage != nil
                || resolvedImageURL != nil
            if homeHeroV2ShowsSelectedMainKindArtwork
                && (hasSelectedCategory || hasPageArtwork) {
                let fallbackImage = category?.localImage ?? page.localImage ?? category.flatMap {
                    UIImage(systemName: HomeCategoryModel.indicatorSymbol(for: $0))?.withTintColor(.ppTextSecondary, renderingMode: .alwaysOriginal)
                }
                return HomeHeroV2ArtworkAsset(
                    imageName: nil,
                    localImage: fallbackImage,
                    // Match `PPMainKindsCell`: show the resolved local artwork
                    // first, then let the shared image loader replace it with
                    // the category's current remote image when available.
                    remoteImageURL: resolvedImageURL,
                    usesCategoryArtworkTreatment: true,
                    extendsFromTopAnchor: page.usesHeroImageURL || selectedCategoryID == nil,
                    categoryID: selectedCategoryID
                )
            }
            // Preserve the Lottie file reference (`Shop2.json`) and temporarily hide it for "All Categories".
            return HomeHeroV2ArtworkAsset(
                animationName: "Shop2.json",
                isHidden: true
            )
        case .petOnboarding:
            return HomeHeroV2ArtworkAsset(
                animationName:
                    "LottieAnimations/Boy Giving Food To Rabbit New.json",
                loadsFromFirebase: true
            )
        case .pharmacy:
            return HomeHeroV2ArtworkAsset(animationName: "PetMedicine")
        }
    }

    private func normalizedHeroImageURL(_ imageURL: String?) -> String? {
        guard let imageURL else { return nil }
        let trimmed = imageURL.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        return trimmed.isEmpty ? nil : trimmed
    }
}

/// The artwork stays still while its plate softly changes contour. Core
/// Animation owns the loop, so the image, copy and Home feed do not redraw on
/// every frame. The same existing membrane geometry supplies the static state.
@available(iOS 15.0, *)
private struct HomeHeroV2LivingPlate: View {
    let accent: UIColor
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.homeVerticalScrollActive) private var verticalScrollActive
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme
    @State private var mounted = false

    var body: some View {
        HomeHeroV2PlateRenderer(
            accent: accent,
            motionEnabled: mounted && !reduceMotion && !verticalScrollActive,
            usesStaticShape: reduceMotion,
            isDark: colorScheme == .dark,
            isOpaque: reduceTransparency
        )
        .onAppear { mounted = true }
        .onDisappear { mounted = false }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

@available(iOS 15.0, *)
private struct HomeHeroV2PlateRenderer: UIViewRepresentable {
    let accent: UIColor
    let motionEnabled: Bool
    let usesStaticShape: Bool
    let isDark: Bool
    let isOpaque: Bool

    func makeUIView(context: Context) -> PlateView { PlateView() }

    func updateUIView(_ view: PlateView, context: Context) {
        view.configure(accent: accent, motionEnabled: motionEnabled, usesStaticShape: usesStaticShape,
                       isDark: isDark, isOpaque: isOpaque)
    }

    static func dismantleUIView(_ view: PlateView, coordinator: ()) {
        view.stop()
    }

    final class PlateView: UIView {
        private let wash = CAGradientLayer()
        private var hasPlayedContour = false
        private let membrane = CAShapeLayer()
        private var lifecycleObservers: [NSObjectProtocol] = []
        private var motionEnabled = false
        private var usesStaticShape = false
        private var lastSize: CGSize = .zero
        private var applicationActive = false

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            isAccessibilityElement = false
            backgroundColor = .clear
            wash.startPoint = CGPoint(x: 0.25, y: 0)
            wash.endPoint = CGPoint(x: 0.85, y: 1)
            wash.locations = [0, 0.55, 1]
            wash.mask = membrane
            layer.addSublayer(wash)
            applicationActive = UIApplication.shared.applicationState == .active
            // UIKit owns this hosting controller's lifecycle. Do not rely on a
            // SwiftUI Scene value that is not supplied by a SwiftUI App root.
            for (name, active) in [
                (UIApplication.didBecomeActiveNotification, true),
                (UIApplication.willResignActiveNotification, false)
            ] {
                lifecycleObservers.append(NotificationCenter.default.addObserver(
                    forName: name, object: nil, queue: .main
                ) { [weak self] _ in
                    Task { @MainActor [weak self] in
                        self?.applicationActive = active
                        self?.updateMotion()
                    }
                })
            }
        }

        required init?(coder: NSCoder) { nil }

        func configure(accent: UIColor, motionEnabled: Bool, usesStaticShape: Bool, isDark: Bool, isOpaque: Bool) {
            self.motionEnabled = motionEnabled
            self.usesStaticShape = usesStaticShape
            let traits = UITraitCollection(userInterfaceStyle: isDark ? .dark : .light)
            let base = UIColor(Color.homeSurface).resolvedColor(with: traits)
            let tint = HomeHeroV2Palette.sourceAccent(accent, traits: traits)
            // Composite opaque colors over the actual surface. Reduce
            // Transparency keeps the same category identity without a wash.
            let near = HomeHeroV2Palette.blend(tint, with: base, ratio: isDark ? 0.42 : 0.23)
            let middle = HomeHeroV2Palette.blend(tint, with: base, ratio: isDark ? 0.28 : 0.14)
            let far = HomeHeroV2Palette.blend(tint, with: base, ratio: isDark ? 0.18 : 0.08)
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            wash.backgroundColor = base.cgColor
            wash.colors = isOpaque
                ? [middle.cgColor, middle.cgColor, middle.cgColor]
                : [near.cgColor, middle.cgColor, far.cgColor]
            CATransaction.commit()
            updateMotion()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            if bounds.size != lastSize {
                lastSize = bounds.size
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                wash.frame = bounds
                membrane.frame = wash.bounds
                membrane.path = platePath(phase: 0)
                membrane.removeAnimation(forKey: "home.plate.contour")
                CATransaction.commit()
            }
            updateMotion()
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            updateMotion()
        }

        private func platePath(phase: CGFloat) -> CGPath {
            PPHomeHeroLivingBlobShape(phase: phase)
                .path(in: CGRect(origin: .zero, size: bounds.size).insetBy(dx: 4, dy: 4)).cgPath
        }

        private var isInViewport: Bool {
            guard let window, bounds.width > 8, bounds.height > 8 else { return false }
            var visibleRect = convert(bounds, to: window).intersection(window.bounds)
            var ancestor: UIView? = self
            while let view = ancestor {
                if view.isHidden || view.alpha < 0.01 { return false }
                if view.clipsToBounds {
                    visibleRect = visibleRect.intersection(view.convert(view.bounds, to: window))
                }
                ancestor = view.superview
            }
            return !visibleRect.isNull && visibleRect.width > 1 && visibleRect.height > 1
        }

        private func updateMotion() {
            // Home's native scroll phase (with its iOS 15–17 gesture fallback)
            // is the single activity authority. Do not add a second per-offset
            // observer or a timer that wakes the main thread during a fling.
            let shouldRun = motionEnabled && applicationActive &&
                !usesStaticShape &&
                !ProcessInfo.processInfo.isLowPowerModeEnabled &&
                isInViewport

            guard shouldRun else {
                // The contour is a separate mask layer. Pausing only the wash
                // leaves this path animation running underneath the scroll.
                if membrane.animation(forKey: "home.plate.contour") != nil {
                    membrane.removeAnimation(forKey: "home.plate.contour")
                }
                pauseWashMotion()
                return
            }

            if !hasPlayedContour, membrane.animation(forKey: "home.plate.contour") == nil {
                hasPlayedContour = true
                // Integer harmonics close exactly after one revolution. Sampling
                // once leaves interpolation with Core Animation, off the feed.
                let contour = CAKeyframeAnimation(keyPath: "path")
                contour.values = (0...60).map { platePath(phase: CGFloat($0) / 60 * .pi * 2) }
                contour.duration = 3.6
                contour.repeatCount = 1
                contour.calculationMode = .linear
                membrane.add(contour, forKey: "home.plate.contour")
            }

            if wash.speed == 0 {
                let pausedTime = wash.timeOffset
                wash.speed = 1
                wash.timeOffset = 0
                wash.beginTime = 0
                wash.beginTime = wash.convertTime(CACurrentMediaTime(), from: nil) - pausedTime
            }
        }

        private func pauseWashMotion() {
            guard wash.speed != 0 else { return }
            let pausedTime = wash.convertTime(CACurrentMediaTime(), from: nil)
            wash.speed = 0
            wash.timeOffset = pausedTime
        }

        func stop() {
            lifecycleObservers.forEach(NotificationCenter.default.removeObserver)
            lifecycleObservers.removeAll()
            membrane.removeAllAnimations()
            wash.removeAllAnimations()
            motionEnabled = false
        }
    }
}

// MARK: - Artwork

struct HomeHeroV2ArtworkAsset {
    var animationName: String?
    var imageName: String?
    var localImage: UIImage?
    var remoteImageURL: String?
    var usesCategoryArtworkTreatment: Bool
    var extendsFromTopAnchor: Bool
    var categoryID: Int?
    var loadsFromFirebase: Bool
    var isHidden: Bool

    /// True only for the marketplace All-categories scope: category artwork is
    /// resolved but no single `categoryID` is selected. That artwork is a
    /// composite illustration, so the hero presents it unmasked.
    var presentsAllCategoriesScope: Bool {
        usesCategoryArtworkTreatment && categoryID == nil
    }

    init(
        animationName: String? = nil,
        imageName: String? = nil,
        localImage: UIImage? = nil,
        remoteImageURL: String? = nil,
        usesCategoryArtworkTreatment: Bool = false,
        extendsFromTopAnchor: Bool = false,
        categoryID: Int? = nil,
        loadsFromFirebase: Bool = false,
        isHidden: Bool = false
    ) {
        self.animationName = animationName
        self.imageName = imageName
        self.localImage = localImage
        self.remoteImageURL = remoteImageURL
        self.usesCategoryArtworkTreatment = usesCategoryArtworkTreatment
        self.extendsFromTopAnchor = extendsFromTopAnchor
        self.categoryID = categoryID
        self.loadsFromFirebase = loadsFromFirebase
        self.isHidden = isHidden
    }
}

/// Home category artwork shares the SwiftUI and product image cache.
@available(iOS 15.0, *)
private struct HomeHeroV2MainKindArtwork: UIViewRepresentable {
    // Rebind the existing UIKit view on sign-in/out even when the URL is unchanged.
    @ObservedObject private var imageAccount = AppFeedImageScopeObserver.shared
    let urlString: String
    let placeholder: UIImage?

    final class Coordinator {
        weak var imageView: UIImageView?
        var boundURL: String?
        var boundScope: String?
        var generation: UInt = 0
        var task: AppRemoteImageTask?
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> UIView {
        let container = UIView()
        container.backgroundColor = .clear
        container.clipsToBounds = true
        container.isUserInteractionEnabled = false

        let imageView = UIImageView()
        imageView.backgroundColor = .clear
        imageView.contentMode = .scaleAspectFit
        imageView.clipsToBounds = true
        imageView.isAccessibilityElement = false
        imageView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(imageView)
        NSLayoutConstraint.activate([
            imageView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            imageView.topAnchor.constraint(equalTo: container.topAnchor),
            imageView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])
        context.coordinator.imageView = imageView
        return container
    }

    func updateUIView(_ container: UIView, context: Context) {
        guard let imageView = context.coordinator.imageView else { return }
        // Layout and content mode are established once in makeUIView.
        // A render pass with the same scoped URL must not recreate artwork.
        let scope = AppRemoteImagePipeline.bindingScope
        guard context.coordinator.boundURL != urlString ||
                context.coordinator.boundScope != scope else {
            if imageView.image == nil {
                imageView.image = placeholder?.withRenderingMode(.alwaysOriginal)
            }
            return
        }
        context.coordinator.generation &+= 1
        let expectedGeneration = context.coordinator.generation
        context.coordinator.boundURL = urlString
        context.coordinator.boundScope = scope

        context.coordinator.task?.cancel()
        context.coordinator.task = nil
        let targetSize = CGSize(width: 320, height: 320)
        if let cached = AppRemoteImagePipeline.cachedThumbnail(urlString: urlString, displaySize: targetSize),
           AppRemoteImagePipeline.bindingScope == scope {
            imageView.image = cached.withRenderingMode(.alwaysOriginal)
            return
        }
        imageView.image = placeholder?.withRenderingMode(.alwaysOriginal)
        context.coordinator.task = AppRemoteImagePipeline.load(
            urlString: urlString, displaySize: targetSize
        ) { [weak imageView, weak coordinator = context.coordinator] image in
            guard let imageView, let coordinator,
                  coordinator.generation == expectedGeneration,
                  coordinator.boundURL == urlString,
                  coordinator.boundScope == scope,
                  AppRemoteImagePipeline.bindingScope == scope, let image else { return }
            imageView.image = image.withRenderingMode(.alwaysOriginal)
        }
    }

    static func dismantleUIView(
        _ container: UIView,
        coordinator: Coordinator
    ) {
        coordinator.generation &+= 1
        coordinator.boundURL = nil
        coordinator.boundScope = nil
        if let imageView = coordinator.imageView {
            coordinator.task?.cancel()
            coordinator.task = nil
            imageView.image = nil
        }
        coordinator.imageView = nil
    }
}

@available(iOS 15.0, *)
private struct HomeHeroV2Artwork: View {
    let asset: HomeHeroV2ArtworkAsset
    let accent: Color
    let side: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        content
            .frame(width: side, height: side)
            .scaleEffect(speciesScale)
            .offset(
                x: layoutDirection == .leftToRight ? -speciesOffset.width : speciesOffset.width,
                y: speciesOffset.height
            )
            .scaleEffect(
                x: layoutDirection == .leftToRight ? -1 : 1,
                y: 1
            )
            .accessibilityHidden(true)
    }

    private var speciesScale: CGFloat {
        guard asset.usesCategoryArtworkTreatment else { return 1 }
        return HomeSpeciesArtworkTreatment.resolved(
            for: asset.categoryID ?? 0
        ).scale
    }

    private var speciesOffset: CGSize {
        guard asset.usesCategoryArtworkTreatment else { return .zero }
        return HomeSpeciesArtworkTreatment.resolved(
            for: asset.categoryID ?? 0
        ).offset(for: side)
    }

    @ViewBuilder
    private var content: some View {
        if asset.isHidden {
            Color.clear
        } else if let remoteImageURL = asset.remoteImageURL,
           asset.usesCategoryArtworkTreatment {
            HomeHeroV2MainKindArtwork(
                urlString: remoteImageURL,
                placeholder: asset.localImage
            )
            .frame(width: side, height: side)
            .clipped()
        } else if let remoteImageURL = asset.remoteImageURL {
            HomeRemoteImage(
                urlString: remoteImageURL,
                placeholder: asset.localImage,
                contentMode: .scaleAspectFit, displaySize: CGSize(width: side, height: side)
            )
            .clipShape(Circle())
            .overlay {
                Circle()
                    .strokeBorder(Color.white.opacity(0.28), lineWidth: 0.85)
            }
        } else if let localImage = asset.localImage {
            Image(uiImage: localImage)
                .resizable()
                .scaledToFit()
        } else if let imageName = asset.imageName {
            Image(imageName)
                .resizable()
                .scaledToFit()
        } else if let animationName = asset.animationName {
            HomeHeroLottieRepresentable(
                animationName: animationName,
                loadsFromFirebase: asset.loadsFromFirebase,
                playbackEnabled: false,
                tintColor: lottieTintColor(for: animationName)
            )
            .scaleEffect(lottieScale(for: animationName))
        }
    }

    @ViewBuilder
    private var placeholder: some View {
        if let localImage = asset.localImage {
            Image(uiImage: localImage)
                .resizable()
                .scaledToFit()
        } else {
            Color.clear
        }
    }

    private func lottieScale(for animationName: String) -> CGFloat {
        if animationName == "Shop2.json" { return 0.78 }
        return animationName == "petstore" ? 0.68 : 0.82
    }

    /// Marketplace artwork is a commerce identity mark, not body content, so
    /// its baked Lottie fills and strokes follow the canonical marketplace
    /// commerce accent (`ppQuickActionShopping`) instead of primary text ink.
    /// This matches the marketplace destination tint used across Home and the
    /// V1 hero, keeps the mark inside the brand rose family rather than reading
    /// as flat black, and adapts automatically in dark mode. Other hero
    /// animations retain the stable V2 primary accent.
    private func lottieTintColor(for animationName: String) -> UIColor {
        let assetName = animationName
            .split(separator: "/")
            .last
            .map(String.init)?
            .lowercased()
        if assetName == "shop2.json" || assetName == "bag2.json" {
            return .ppQuickActionShopping
        }
        return UIColor(accent)
    }
}

// MARK: - Companion portrait
/// A sculpted, asymmetric photographic window. The pet photo is never mirrored.
private struct HomeCompanionPortraitShape: Shape {
    func path(in rect: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + rect.width * x, y: rect.minY + rect.height * y)
        }
        var path = Path()
        path.move(to: p(0.34, 0.045))
        path.addCurve(to: p(0.96, 0.33), control1: p(0.74, -0.02), control2: p(1.00, 0.02))
        path.addCurve(to: p(0.72, 0.84), control1: p(0.92, 0.59), control2: p(0.77, 0.69))
        path.addCurve(to: p(0.26, 0.97), control1: p(0.64, 1.04), control2: p(0.37, 1.01))
        path.addCurve(to: p(0.055, 0.51), control1: p(0.07, 0.91), control2: p(0.015, 0.74))
        path.addCurve(to: p(0.34, 0.045), control1: p(0.11, 0.28), control2: p(0.13, 0.10))
        path.closeSubpath()
        return path
    }
}

@available(iOS 15.0, *)
private struct HomeCompanionPortrait: View {
    let urlString: String
    let accent: Color
    let side: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.scenePhase) private var scenePhase
    @State private var revealed = false

    var body: some View {
        let mask = HomeCompanionPortraitShape()
        let portraitHeight = side * 0.84
        ZStack {
            if !reduceTransparency {
                mask.fill(accent.opacity(0.09))
                    .rotationEffect(.degrees(-11))
                    .scaleEffect(1.05)
            }
            HomeRemoteImage(urlString: urlString, placeholder: nil, contentMode: .scaleAspectFill,
                            displaySize: CGSize(width: side, height: side), isPetPortrait: true)
                .frame(width: side, height: side)
                .frame(width: side, height: portraitHeight, alignment: .top)
                .clipShape(mask)
                .overlay {
                    mask.stroke(Color.white.opacity(0.85), lineWidth: 1)
                }
                .scaleEffect(reduceMotion || revealed ? 1 : 0.97)
                .rotationEffect(.degrees(reduceMotion || revealed ? 0 : 3))
            if !reduceTransparency {
                mask.trim(from: 0.02, to: 0.24)
                    .stroke(accent.opacity(0.65), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                    .scaleEffect(1.035)
            }
        }
        .frame(width: side, height: portraitHeight)
        .contentShape(mask)
        .onAppear {
            if reduceMotion || scenePhase != .active { revealed = true }
            else { withAnimation(.spring(response: 0.52, dampingFraction: 0.83)) { revealed = true } }
        }
        .onChange(of: reduceMotion) { value in
            if value { settlePortrait() }
        }
        .onChange(of: scenePhase) { phase in
            if phase != .active { settlePortrait() }
        }
        .accessibilityHidden(true)
    }

    private func settlePortrait() {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) { revealed = true }
    }
}

// MARK: - Swipe grip

/// Quiet paging affordance attached to the card edge. It remains decorative;
/// the entire card owns the swipe gesture and adjustable accessibility action.
@available(iOS 15.0, *)
private struct HomeHeroV2SwipeGrip: View {
    let accent: Color
    let reduceTransparency: Bool

    var body: some View {
        HStack(spacing: HomeHeroV2Metrics.gripBarSpacing) {
            ForEach(0..<3, id: \.self) { _ in
                Capsule(style: .continuous)
                    .fill(accent.opacity(0.52))
                    .frame(
                        width: HomeHeroV2Metrics.gripBarWidth,
                        height: HomeHeroV2Metrics.gripBarHeight
                    )
            }
        }
        .frame(
            width: HomeHeroV2Metrics.gripWidth,
            height: HomeHeroV2Metrics.gripHeight
        )
        .background {
            Capsule(style: .continuous)
                .fill(
                    reduceTransparency
                        ? Color.ppSurfaceRaised
                        : accent.opacity(0.08)
                )
        }
        .overlay {
            Capsule(style: .continuous)
                .strokeBorder(accent.opacity(0.20), lineWidth: 0.7)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Skeleton

@available(iOS 15.0, *)
struct HomeHeroV2Skeleton: View {
    let height: CGFloat

    var body: some View {
        HStack(spacing: PPSpace.lg) {
                VStack(alignment: .leading, spacing: PPSpace.md) {
                    Capsule().fill(Color.ppSeparator).frame(width: 78, height: 10)
                    Capsule().fill(Color.ppSeparator).frame(width: 150, height: 22)
                    Capsule().fill(Color.ppSeparator).frame(width: 164, height: 13)
                    Capsule().fill(Color.ppSeparator).frame(width: 126, height: 13)
                    Capsule()
                        .fill(Color.ppPrimary.opacity(0.16))
                        .frame(width: 140, height: HomeHeroV2Metrics.primaryHeight)
                }

                Spacer(minLength: 0)

                // Matches the live plate's lens proportion so the loading state
                // does not settle into a shorter shape once content arrives.
                Ellipse()
                    .fill(Color.ppSecondarySurface)
                    .frame(
                        width: HomeHeroV2Metrics.skeletonPlateInk,
                        height: HomeHeroV2Metrics.skeletonPlateInk
                            * HomeHeroV2Metrics.plateHeightRatio
                    )
        }
        .padding(HomeHeroV2Metrics.cardContentInset)
        .frame(height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            HomeModelAdapter.localized(
                "home_pulse_loading",
                fallback: "Loading Home"
            )
        )
    }
}

// MARK: - Motion + interaction modifiers

private struct HomeHeroV2PressStyle: ButtonStyle {
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(reduceMotion || !configuration.isPressed ? 1 : 0.985)
            .brightness(configuration.isPressed ? -0.035 : 0)
            .animation(
                reduceMotion ? nil : .easeOut(duration: 0.14),
                value: configuration.isPressed
            )
    }
}

private struct HomeHeroV2PageMotionModifier: ViewModifier {
    let pageID: AnyHashable
    let reduceMotion: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if reduceMotion {
            content.animation(nil, value: pageID)
        } else {
            content.animation(
                .easeInOut(duration: 0.28),
                value: pageID
            )
        }
    }
}

/// Owns the horizontal pan independently of SwiftUI's vertical ScrollView
/// recognizer. Its passive probe measures the card region; it does not cover
/// buttons, replace the scroll delegate, or install a competing gesture overlay.
struct HomeHeroPagingPan: UIViewRepresentable {
    let isRTL: Bool
    let onInteractionChanged: (Bool) -> Void
    var onTravel: ((CGFloat) -> Void)? = nil
    let onAdvance: (Int) -> Void

    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.isUserInteractionEnabled = false
        view.accessibilityElementsHidden = true
        view.configure(isRTL: isRTL, onInteractionChanged: onInteractionChanged, onTravel: onTravel, onAdvance: onAdvance)
        return view
    }

    func updateUIView(_ view: ProbeView, context: Context) {
        view.configure(isRTL: isRTL, onInteractionChanged: onInteractionChanged, onTravel: onTravel, onAdvance: onAdvance)
        view.attachIfNeeded()
    }

    static func dismantleUIView(_ view: ProbeView, coordinator: ()) {
        view.detach()
    }

    final class ProbeView: UIView, UIGestureRecognizerDelegate {
        private weak var scroll: UIScrollView?
        private var isRTL = false
        private var interaction: ((Bool) -> Void)?
        private var advance: ((Int) -> Void)?
        private var travel: ((CGFloat) -> Void)?
        private var interacting = false
        private lazy var pan: UIPanGestureRecognizer = {
            let gesture = UIPanGestureRecognizer(target: self, action: #selector(panChanged(_:)))
            gesture.delegate = self
            gesture.minimumNumberOfTouches = 1
            gesture.maximumNumberOfTouches = 1
            gesture.cancelsTouchesInView = true
            gesture.delaysTouchesBegan = false
            gesture.delaysTouchesEnded = false
            return gesture
        }()

        func configure(isRTL: Bool, onInteractionChanged: @escaping (Bool) -> Void,
                       onTravel: ((CGFloat) -> Void)?, onAdvance: @escaping (Int) -> Void) {
            self.isRTL = isRTL
            interaction = onInteractionChanged
            travel = onTravel
            advance = onAdvance
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window == nil { detach() } else { attachIfNeeded() }
        }

        override func didMoveToSuperview() {
            super.didMoveToSuperview()
            if superview == nil { detach() } else { attachIfNeeded() }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            attachIfNeeded()
        }

        func attachIfNeeded() {
            guard window != nil else { return }
            var ancestor = superview
            while let view = ancestor {
                if let candidate = view as? UIScrollView {
                    guard scroll !== candidate else { return }
                    detach()
                    scroll = candidate
                    candidate.addGestureRecognizer(pan)
                    return
                }
                ancestor = view.superview
            }
            detach()
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            // Reject touches elsewhere in the feed before recognizing a pan.
            guard window != nil, !bounds.isEmpty else { return false }
            return bounds.contains(touch.location(in: self))
        }

        override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard gestureRecognizer === pan, let scroll else { return false }
            let velocity = pan.velocity(in: scroll)
            let translation = pan.translation(in: scroll)
            let delta = abs(velocity.x) + abs(velocity.y) > 1 ? velocity : translation
            return abs(delta.x) > abs(delta.y) * 1.2
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            // The native vertical pan may track the same touch. We never
            // recognize vertical movement and do not disable navigation gestures.
            guard let scroll else { return false }
            return gestureRecognizer === pan && otherGestureRecognizer === scroll.panGestureRecognizer
        }

        @objc private func panChanged(_ gesture: UIPanGestureRecognizer) {
            guard let scroll else { return }
            switch gesture.state {
            case .began:
                setInteracting(true)
            case .changed:
                travel?(gesture.translation(in: scroll).x)
            case .ended:
                let translation = gesture.translation(in: scroll)
                let velocity = gesture.velocity(in: scroll)
                let direction = HomePromotionPaging.swipeDirection(
                    dx: Double(translation.x), dy: Double(translation.y),
                    vx: Double(velocity.x), vy: Double(velocity.y), isRTL: isRTL
                )
                // Advance from the current store cursor, before resuming rotation.
                if direction != 0 { advance?(direction) }
                setInteracting(false)
            case .cancelled, .failed:
                setInteracting(false)
            default: break
            }
        }

        private func setInteracting(_ value: Bool) {
            guard interacting != value else { return }
            interacting = value
            interaction?(value)
        }

        func detach() {
            scroll?.removeGestureRecognizer(pan)
            scroll = nil
            setInteracting(false)
        }
    }
}

struct HomeHeroV2PagingGestureModifier: ViewModifier {
    let isEnabled: Bool
    let selectedIndex: Int
    let pageCount: Int
    let layoutDirection: LayoutDirection
    let onSelect: (Int) -> Void
    let onAdvance: ((Int) -> Void)?
    let onInteractionChanged: (Bool) -> Void

    func body(content: Content) -> some View {
        content.background {
            if isEnabled && pageCount > 1 {
                HomeHeroPagingPan(
                    isRTL: layoutDirection == .rightToLeft,
                    onInteractionChanged: onInteractionChanged,
                    onAdvance: { direction in
                        if let onAdvance { onAdvance(direction) }
                        else { onSelect(HomePromotionPaging.next(index: selectedIndex, direction: direction, count: pageCount)) }
                    }
                )
            }
        }
        .onDisappear { onInteractionChanged(false) }
    }
}

struct HomeHeroV2PagingAccessibilityModifier: ViewModifier {
    let isEnabled: Bool
    let selectedIndex: Int
    let pageCount: Int
    let onSelect: (Int) -> Void
    let onAdvance: ((Int) -> Void)?

    @ViewBuilder
    func body(content: Content) -> some View {
        if isEnabled {
            content
                .accessibilityValue(
                    String(
                        format: HomeModelAdapter.localized(
                            "home_pulse_page_position_a11y",
                            fallback: "%1$d of %2$d"
                        ),
                        selectedIndex + 1,
                        pageCount
                    )
                )
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment:
                        if let onAdvance { onAdvance(1) } else { onSelect((selectedIndex + 1) % max(pageCount, 1)) }
                    case .decrement:
                        if let onAdvance {
                            onAdvance(-1)
                        } else {
                            onSelect((selectedIndex - 1 + max(pageCount, 1)) % max(pageCount, 1))
                        }
                    @unknown default:
                        break
                    }
                }
        } else {
            content
        }
    }
}


// MARK: - Identity accent safety

/// Contrast ladder for the hero's live category accent.
///
/// Ported from the same policy the species rail already applies to a MainKind
/// color: keep the authored identity color when it is legible, otherwise walk
/// toward primary text and the brand until it is. Firebase owns the category
/// palette, so the hero cannot assume a usable value.
enum HomeHeroV2Palette {
    static func sourceAccent(_ candidate: UIColor, traits: UITraitCollection) -> UIColor {
        opaque(candidate.resolvedColor(with: traits)) ?? UIColor.ppPrimary.resolvedColor(with: traits)
    }

    static func actionForeground(on background: UIColor) -> UIColor {
        .white
    }

    static func identityAccent(
        _ candidate: UIColor,
        traits: UITraitCollection,
        on background: UIColor? = nil,
        increasedContrast: Bool = false
    ) -> UIColor {
        let surface = (background ?? UIColor.ppSurfaceRaised).resolvedColor(with: traits)
        let text = UIColor.ppTextPrimary.resolvedColor(with: traits)
        let brand = UIColor.ppPrimary.resolvedColor(with: traits)
        // Use this ladder for colored text on a surface. Filled actions use
        // their unmodified category color with a separately matched label.
        let required: CGFloat = increasedContrast ? 7 : 4.5

        let base = opaque(candidate.resolvedColor(with: traits)) ?? brand
        let ladder: [UIColor] = [
            base,
            blend(base, with: text, ratio: 0.72),
            blend(base, with: text, ratio: 0.52),
            brand,
            blend(brand, with: text, ratio: 0.58),
        ]
        for color in ladder where contrastRatio(color, surface) >= required {
            return color
        }
        return text
    }

    /// The profile subtitle and Switch share one shade across two backgrounds.
    /// Keep the pet's category hue as contrast increases.
    static func profileInk(
        _ candidate: UIColor, traits: UITraitCollection, switchSurface: UIColor, increasedContrast: Bool
    ) -> UIColor {
        let base = sourceAccent(candidate, traits: traits)
        let surface = UIColor.ppSurface.resolvedColor(with: traits)
        let text = UIColor.ppTextPrimary.resolvedColor(with: traits)
        let required: CGFloat = increasedContrast ? 7 : 4.5
        let weights: [CGFloat] = [1, 0.72, 0.52, 0.36, 0.24]
        for weight in weights {
            let shade = blend(base, with: text, ratio: weight)
            if contrastRatio(shade, surface) >= required && contrastRatio(shade, switchSurface) >= required {
                return shade
            }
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

    fileprivate static func contrastRatio(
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

// MARK: - Hero porcelain surface

/// A quiet vertical porcelain fade: crisp white at the top, with the active
/// pet category softly blended into the existing elevated surface at the bottom.
/// Dark and accessibility overrides stay solid and high-contrast.
@available(iOS 15.0, *)
private struct HomeHeroPorcelainSurface: View {
    let shape: RoundedRectangle
    let petCategoryAccent: UIColor?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.displayScale) private var displayScale

    private var increasedContrast: Bool { contrast == .increased }

    /// The original bottom surface remains the fallback. When a pet profile
    /// owns the active marketplace scope, blend only a restrained amount of
    /// its category identity into that existing surface tone.
    private var bottomSurfaceColor: Color {
        guard let petCategoryAccent else { return .homeRaisedSurface }
        let traits = UITraitCollection(
            userInterfaceStyle: colorScheme == .dark ? .dark : .light
        )
        let base = UIColor.ppSurfaceElevated.resolvedColor(with: traits)
        let accent = HomeHeroV2Palette.sourceAccent(
            petCategoryAccent,
            traits: traits
        )
        let blended = HomeHeroV2Palette.blend(
            accent,
            with: base,
            ratio: 0.16
        )
        return Color(uiColor: blended)
    }

    var body: some View {
        let isDark = colorScheme == .dark
        Group {
            if isDark || increasedContrast || reduceTransparency {
                shape.fill(isDark ? Color.ppSurfaceElevated : Color.homeRaisedSurface)
            } else {
                shape.fill(
                    LinearGradient(
                        stops: [
                            .init(color: .white, location: 0),
                            .init(color: .white, location: 0.28),
                            .init(color: bottomSurfaceColor, location: 1)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }
        }
        .animation(
            reduceMotion ? nil : .easeInOut(duration: 0.24),
            value: bottomSurfaceColor
        )
        .shadow(
            color: Color.black.opacity(reduceTransparency || increasedContrast ? 0 : (isDark ? 0.06 : 0.015)),
            radius: 2, x: 0, y: 1
        )
        .overlay {
            shape.strokeBorder(
                increasedContrast ? Color.ppTextPrimary : Color.ppSurfaceBorder.opacity(isDark ? 0.62 : 0.46),
                lineWidth: increasedContrast ? 1.5 : 1 / max(displayScale, 2)
            )
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Living Species Dock

@available(iOS 15.0, *)
private struct HomeHeroSpeciesDock: View {
    let categories: [HomeCategoryModel]
    let selectedCategoryID: Int?
    let accent: Color
    let isRightToLeft: Bool
    let onSelect: (HomeCategoryModel?) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HomeCategoriesStripView(
            categories: categories,
            selectedCategoryID: selectedCategoryID,
            accent: accent,
            isRightToLeft: isRightToLeft,
            reduceMotion: reduceMotion,
            onSelect: onSelect,
            accessibilityPrefix: "home.hero.mainKind"
        )
    }
}

// MARK: - Living Companion · Doha Walk

/// The artwork is drawn from the trailing edge. Mirror only its coordinates,
/// keeping the host's drag in physical screen points in either language.
@available(iOS 15.0, *)
private struct HomeDohaLayer: View {
    var width: CGFloat = 390
    var height: CGFloat = 235
    let draw: (inout GraphicsContext) -> Void

    @Environment(\.layoutDirection) private var direction

    var body: some View {
        Canvas { context, size in
            if direction == .leftToRight {
                context.translateBy(x: size.width, y: 0)
                context.scaleBy(x: -1, y: 1)
            }
            context.scaleBy(x: size.width / width, y: size.height / height)
            draw(&context)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

@available(iOS 15.0, *)
struct HomeDohaSky: View {
    let motionAllowed: Bool
    let compact: Bool
    let travel: CGFloat

    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var settled = false

    private var dark: Bool { scheme == .dark }
    private var moving: Bool { motionAllowed && !reduceMotion }
    private var cloud: Color { Color(hex: dark ? 0x928AA5 : 0xFFF7E7) }
    private var horizonHeight: CGFloat {
        if typeSize.isAccessibilitySize { return compact ? 100 : 140 }
        return compact ? 158 : 300
    }

    var body: some View {
        let shift = moving ? min(56, max(-56, travel)) : 0
        let arriving = moving && !settled
        ZStack(alignment: .bottom) {
            sky
            ZStack {
                ZStack {
                    disc
                        .offset(x: shift * 0.12, y: arriving ? 6 : 0)
                    HomeDohaLayer { context in
                        context.fill(HomeDohaPaths.clouds, with: .color(cloud))
                        context.fill(HomeDohaPaths.stars, with: .color(Color(hex: 0xFFFCDA)))
                    }
                    .offset(x: shift * 0.2 + (arriving ? 9 : 0))
                    city.offset(x: shift * 0.38)
                }
                .frame(maxWidth: 510)
                .frame(maxWidth: .infinity, alignment: .trailing)
                water
            }
            .frame(maxHeight: horizonHeight)
        }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { arriveIfReady() }
        .onChange(of: moving) { _ in arriveIfReady() }
        .transaction { if !moving { $0.animation = nil } }
    }

    // The UIKit host supplies foreground, scroll, connectivity and assistive gates.
    private func arriveIfReady() {
        guard moving, !settled else { return }
        withAnimation(.easeOut(duration: 1.2)) { settled = true }
    }

    @ViewBuilder private var sky: some View {
        if contrast == .increased {
            Color.ppSurfaceElevated
        } else {
            let warmth = compact ? (dark ? 0x28314C : 0xF9D8B4) : (dark ? 0x272F4A : 0xFBE3C7)
            let air = compact ? (dark ? 0x3F3B54 : 0xFFEFE2) : (dark ? 0x342E40 : 0xFFF6EB)
            LinearGradient(
                colors: [Color(hex: warmth), Color(hex: air), Color(hex: air)],
                startPoint: .topTrailing, endPoint: .bottomLeading
            )
        }
    }

    private var disc: some View {
        HomeDohaLayer { context in
            if dark {
                context.fill(HomeDohaPaths.moon, with: .color(Color(hex: 0xFFE7B6)))
            } else {
                context.fill(HomeDohaPaths.halo, with: .color(Color(hex: 0xFFF7D8).opacity(0.23)))
                context.fill(HomeDohaPaths.sun, with: .color(Color(hex: 0xFFE9A3)))
                context.fill(HomeDohaPaths.light, with: .color(Color(hex: 0xFFF4C4)))
            }
        }
    }

    private var city: some View {
        HomeDohaLayer { context in
            context.fill(HomeDohaPaths.towers, with: .color(Color(hex: dark ? 0x4E4B69 : 0xEEC19C)))
            context.fill(HomeDohaPaths.facades, with: .color(Color(hex: dark ? 0x736682 : 0xD79F87)))
            context.stroke(HomeDohaPaths.windows, with: .color(cloud.opacity(0.65)), lineWidth: 1.5)
        }
    }

    private var water: some View {
        HomeDohaLayer { context in
            context.fill(HomeDohaPaths.bay, with: .color(Color(hex: dark ? 0x497283 : 0xC0D8C8)))
            context.stroke(HomeDohaPaths.reflections, with: .color(cloud),
                           style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
            context.fill(HomeDohaPaths.shore, with: .color(Color(hex: dark ? 0x36535F : 0x80B9B0)))
        }
    }
}

/// Drawn in front of the animal, with a continuous lower edge into the action row.
@available(iOS 15.0, *)
struct HomeDohaRidge: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        HomeDohaLayer(height: 58) { context in
            context.fill(HomeDohaPaths.edge, with: .color(Color(hex: dark ? 0x416763 : 0xA6C9B6)))
            context.fill(HomeDohaPaths.ledge, with: .color(Color.ppSurfaceElevated))
            context.stroke(HomeDohaPaths.trail, with: .color(Color(hex: dark ? 0x89627A : 0xD6B6AF)),
                           style: StrokeStyle(lineWidth: 1.8, lineCap: .round, dash: [4, 5]))
            context.fill(HomeDohaPaths.leaves, with: .color(Color(hex: dark ? 0x83B0A3 : 0x47887F)))
        }
    }
}

/// The order disclosure owns the hit area, accessible name and expanded state.
@available(iOS 15.0, *)
struct HomeDohaVan: View {
    var body: some View {
        HomeDohaLayer(width: 60, height: 38) { context in
            context.fill(HomeDohaPaths.cargo, with: .color(Color(hex: 0xBF3053)))
            context.fill(HomeDohaPaths.cab, with: .color(Color(hex: 0xF4AD61)))
            context.fill(HomeDohaPaths.windshield, with: .color(Color(hex: 0xD7EDED)))
            context.stroke(HomeDohaPaths.bumper, with: .color(Color(hex: 0x5A363A)),
                           style: StrokeStyle(lineWidth: 3, lineCap: .round))
            context.fill(HomeDohaPaths.wheels, with: .color(Color(hex: 0x342836)))
            context.stroke(HomeDohaPaths.wheels, with: .color(Color(hex: 0xFFE6CB)), lineWidth: 2)
            context.fill(HomeDohaPaths.paw, with: .color(Color(hex: 0xFFF3CF)))
        }
        .frame(width: 60, height: 38)
    }
}

/// Fixed vector paths from the selected Doha Walk artwork. The three canvases'
/// view boxes are independent so the seam and van stay legible as the sky grows.
@available(iOS 15.0, *)
private enum HomeDohaPaths {
    private static func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private static func polygon(_ vertices: [(CGFloat, CGFloat)]) -> Path {
        Path { path in
            path.addLines(vertices.map { point($0.0, $0.1) })
            path.closeSubpath()
        }
    }

    private static func strokes(_ segments: [(CGFloat, CGFloat, CGFloat, CGFloat)]) -> Path {
        Path { path in
            for (x, y, endX, endY) in segments {
                path.move(to: point(x, y))
                path.addLine(to: point(endX, endY))
            }
        }
    }

    static let halo = Path(ellipseIn: CGRect(x: 22, y: 11, width: 128, height: 128))
    static let sun = Path(ellipseIn: CGRect(x: 32, y: 21, width: 108, height: 108))
    static let light = Path(ellipseIn: CGRect(x: 37, y: 26, width: 98, height: 98))
    static let moon = Path { path in
        path.move(to: point(98, 19))
        path.addCurve(to: point(55, 56), control1: point(75, 15), control2: point(55, 33))
        path.addCurve(to: point(125, 73), control1: point(55, 94), control2: point(106, 107))
        path.addCurve(to: point(98, 19), control1: point(99, 69), control2: point(84, 42))
        path.closeSubpath()
    }
    static let clouds = Path { path in
        path.move(to: point(-33, 61))
        path.addCurve(to: point(-14, 50), control1: point(-31, 54), control2: point(-23, 49))
        path.addCurve(to: point(27, 46), control1: point(-10, 34), control2: point(16, 23))
        path.addCurve(to: point(50, 61), control1: point(41, 43), control2: point(49, 51))
        path.closeSubpath()
        path.move(to: point(124, 88))
        path.addQuadCurve(to: point(136, 80), control: point(125, 81))
        path.addCurve(to: point(160, 77), control1: point(140, 68), control2: point(154, 67))
        path.addCurve(to: point(174, 88), control1: point(167, 75), control2: point(174, 79))
        path.closeSubpath()
    }
    static let stars = Path { path in
        let lights: [(CGFloat, CGFloat, CGFloat)] = [(165, 43, 8), (35, 93, 6), (223, 34, 4)]
        for (x, y, radius) in lights {
            let center = point(x, y)
            path.move(to: point(x, y - radius))
            path.addQuadCurve(to: point(x + radius, y), control: center)
            path.addQuadCurve(to: point(x, y + radius), control: center)
            path.addQuadCurve(to: point(x - radius, y), control: center)
            path.addQuadCurve(to: point(x, y - radius), control: center)
        }
        path.addEllipse(in: CGRect(x: 116, y: 29, width: 4, height: 4))
        path.addEllipse(in: CGRect(x: 199.4, y: 84.4, width: 3.2, height: 3.2))
    }

    static let towers = polygon([
        (2, 175), (2, 139), (9, 130), (9, 112), (13, 104), (16, 112), (16, 140), (22, 142),
        (22, 115), (28, 115), (28, 106), (34, 106), (34, 115), (39, 115), (39, 156), (44, 156),
        (44, 105), (52, 96), (53, 135), (60, 135), (60, 126), (70, 126), (70, 149), (79, 149),
        (79, 140), (93, 140), (93, 155), (101, 155), (101, 116), (107, 111), (107, 152),
        (111, 152), (111, 108), (121, 106), (121, 148), (133, 148), (133, 117), (139, 111),
        (139, 91), (142, 91), (142, 111), (146, 117), (146, 138), (154, 138), (154, 125),
        (167, 127), (167, 142), (172, 142), (180, 114), (186, 144), (195, 144), (195, 133),
        (203, 133), (203, 143), (216, 146), (216, 175)
    ])
    static let facades = Path { path in
        path.move(to: point(36, 161))
        path.addQuadCurve(to: point(34, 136), control: point(32, 152))
        path.addQuadCurve(to: point(41, 119), control: point(36, 120))
        path.addLine(to: point(44, 118))
        path.addQuadCurve(to: point(48, 135), control: point(48, 123))
        path.addQuadCurve(to: point(45, 162), control: point(48, 147))
        path.closeSubpath()
        path.addPath(polygon([(61, 161), (58, 99), (74, 86), (74, 161)]))
        path.addPath(polygon([(78, 161), (78, 97), (87, 105), (87, 161)]))
        path.addPath(polygon([(90, 161), (93, 115), (98, 113), (99, 161)]))
        path.addPath(polygon([(135, 161), (134, 135), (145, 138), (147, 161)]))
        path.move(to: point(153, 161))
        path.addLine(to: point(153, 146))
        path.addQuadCurve(to: point(161, 99), control: point(151, 119))
        path.addLines([point(161, 99), point(164, 93), point(166, 109), point(170, 114),
                       point(167, 148), point(167, 162), point(153, 161)])
        path.closeSubpath()
        path.move(to: point(179, 161))
        path.addLine(to: point(179, 151))
        path.addCurve(to: point(190, 131), control1: point(179, 140), control2: point(183, 133))
        path.addLine(to: point(190, 161))
        path.closeSubpath()
        path.addPath(polygon([(197, 161), (194, 130), (203, 133), (204, 161)]))
    }
    static let windows = strokes([(64, 102, 64, 140), (69, 97, 69, 141), (82, 110, 82, 144),
                                  (161, 113, 158, 135), (163, 117, 160, 140)])
    static let bay = Path { path in
        path.move(to: point(0, 155))
        path.addQuadCurve(to: point(228, 157), control: point(110, 146))
        path.addLine(to: point(390, 196))
        path.addLine(to: point(390, 239))
        path.addLine(to: point(0, 239))
        path.closeSubpath()
    }
    static let reflections = strokes([(72, 158, 135, 158), (100, 164, 150, 164), (60, 170, 131, 170),
                                      (119, 176, 187, 176), (139, 183, 191, 183)])
    static let shore = Path { path in
        path.move(to: point(371, 208))
        path.addQuadCurve(to: point(103, 184), control: point(171, 154))
        path.addQuadCurve(to: point(0, 184), control: point(35, 214))
        path.addLine(to: point(0, 235))
        path.addLine(to: point(390, 235))
        path.closeSubpath()
    }

    static let edge = Path { path in
        path.move(to: point(0, 17))
        path.addQuadCurve(to: point(143, 27), control: point(58, 1))
        path.addQuadCurve(to: point(317, 32), control: point(228, 53))
        path.addQuadCurve(to: point(413, 32), control: point(406, 11))
        path.addLine(to: point(413, 59))
        path.addLine(to: point(0, 59))
        path.closeSubpath()
    }
    static let ledge = Path { path in
        path.move(to: point(0, 32))
        path.addQuadCurve(to: point(137, 33), control: point(56, 9))
        path.addQuadCurve(to: point(308, 39), control: point(218, 57))
        path.addQuadCurve(to: point(413, 32), control: point(398, 21))
        path.addLine(to: point(413, 59))
        path.addLine(to: point(0, 59))
        path.closeSubpath()
    }
    static let trail = Path { path in
        path.move(to: point(29, 40))
        path.addQuadCurve(to: point(111, 36), control: point(61, 25))
        path.addCurve(to: point(246, 53), control1: point(192, 56), control2: point(212, 58))
    }
    static let leaves = Path { path in
        path.move(to: point(2, 37))
        path.addQuadCurve(to: point(12, 5), control: point(0, 20))
        path.addQuadCurve(to: point(14, 29), control: point(20, 14))
        path.addQuadCurve(to: point(36, 11), control: point(26, 9))
        path.addQuadCurve(to: point(9, 35), control: point(34, 27))
        path.closeSubpath()
        path.move(to: point(158, 46))
        path.addQuadCurve(to: point(157, 23), control: point(152, 32))
        path.addQuadCurve(to: point(166, 43), control: point(168, 29))
        path.addQuadCurve(to: point(186, 23), control: point(175, 21))
        path.addQuadCurve(to: point(165, 47), control: point(186, 39))
        path.closeSubpath()
    }

    static let cargo = Path { path in
        path.move(to: point(4, 8))
        path.addQuadCurve(to: point(9, 3), control: point(4, 3))
        path.addLine(to: point(36, 3))
        path.addQuadCurve(to: point(40, 7), control: point(40, 3))
        path.addLine(to: point(40, 27))
        path.addLine(to: point(3, 27))
        path.closeSubpath()
    }
    static let cab = polygon([(39, 11), (48, 11), (57, 22), (57, 28), (39, 28)])
    static let windshield = polygon([(42, 14), (47, 14), (53, 21), (42, 21)])
    static let bumper = strokes([(3, 27, 57, 27)])
    static let wheels = Path { path in
        path.addEllipse(in: CGRect(x: 8, y: 23, width: 12, height: 12))
        path.addEllipse(in: CGRect(x: 39, y: 23, width: 12, height: 12))
    }
    static let paw = Path { path in
        path.addEllipse(in: CGRect(x: 17.6, y: 7.6, width: 3.3, height: 4.6))
        path.addEllipse(in: CGRect(x: 22.9, y: 7.6, width: 3.3, height: 4.6))
        path.addEllipse(in: CGRect(x: 14.7, y: 11.7, width: 3, height: 4))
        path.addEllipse(in: CGRect(x: 26.1, y: 11.7, width: 3, height: 4))
        path.move(to: point(18, 16))
        path.addCurve(to: point(22, 13), control1: point(20, 14), control2: point(20, 13))
        path.addCurve(to: point(26, 16), control1: point(24, 13), control2: point(24, 14))
        path.addCurve(to: point(23.5, 20.5), control1: point(29, 19), control2: point(26, 22))
        path.addQuadCurve(to: point(20.5, 20.5), control: point(22, 20))
        path.addCurve(to: point(18, 16), control1: point(17.5, 22), control2: point(15, 19))
        path.closeSubpath()
    }
}
