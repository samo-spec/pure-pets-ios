import SwiftUI
import UIKit

// MARK: - Motion geometry

/// The pinned deck has stable row geometry. Only its navigation ownership
/// changes at the real scroll pin seam.
@available(iOS 15.0, *)
enum PPMarketplaceCommandDockV3Metrics {
    static let minimumTouchTarget: CGFloat = 44

    static func commandHeight(accessibilitySize: Bool) -> CGFloat {
        accessibilitySize ? 68 : 60
    }

    static func commandWidth(accessibilitySize: Bool) -> CGFloat {
        accessibilitySize ? 52 : minimumTouchTarget
    }

    static let sectionHeight: CGFloat = 52
    static let handoffDuration: Double = 0.20

    static func usesStackedCommands(availableWidth: CGFloat, accessibilitySize: Bool) -> Bool {
        accessibilitySize || availableWidth < 360
    }
}

@available(iOS 15.0, *)
enum PPMarketplaceCommandDockV3Accessibility {
    static let taxonomyIdentifier = "pp.marketplace.category"
    static let compactTaxonomyIdentifier = "pp.marketplace.category"
    static let speciesIdentifier = "pp.marketplace.category.main-kind"
    static let breedIdentifier = "pp.marketplace.category.subkind"
}

// One opaque, theme-aware finish shared by the status area, identity and dock.
// The restrained tint is uniform so there is no visible seam between rows.
@available(iOS 15.0, *)
struct PPMarketplaceUnifiedDeckSurface: View {
    let accent: UIColor
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Color.ppSurface
            .overlay {
                Color(uiColor: accent)
                    .opacity(contrast == .increased ? 0 : (colorScheme == .dark ? 0.055 : 0.035))
            }
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}

// MARK: - Context identity

@available(iOS 15.0, *)
struct PPMarketplaceIdentityHeaderV3: View {
    @ObservedObject var store: PPMarketplaceDataViewStore
    let availableWidth: CGFloat
    @ObservedObject var pinState: PPMarketplaceDockPinState

    private var isActiveRepresentation: Bool { !pinState.isPinned }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                stackedIdentity
            } else {
                if #available(iOS 16.0, *) {
                    ViewThatFits(in: .horizontal) {
                        inlineIdentity
                        stackedIdentity
                    }
                } else {
                    inlineIdentity
                }
            }
        }
        .frame(maxWidth: maximumWidth)
        .padding(.horizontal, horizontalInset)
        .padding(.vertical, PPSpace.sm)
        .frame(maxWidth: .infinity)
        .background { PPMarketplaceUnifiedDeckSurface(accent: store.accentColor) }
        .accessibilityElement(children: .contain)
        .allowsHitTesting(isActiveRepresentation)
        .accessibilityHidden(!isActiveRepresentation)
    }

    private var inlineIdentity: some View {
        HStack(alignment: .center, spacing: PPSpace.sm) {
            backControl
                .frame(width: controlSize, alignment: .leading)

            contextControl(alignment: .center)

            cartControl
                .frame(width: controlSize, alignment: .trailing)
        }
    }

    private var stackedIdentity: some View {
        VStack(alignment: .leading, spacing: PPSpace.md) {
            HStack(spacing: PPSpace.sm) {
                backControl
                Spacer(minLength: 0)
                cartControl
            }
            contextControl(alignment: .leading)
        }
    }

    @ViewBuilder
    private var backControl: some View {
        if isActiveRepresentation {
            expandedBackButton
                .transition(.identity)
        } else {
            Color.clear.frame(width: controlSize, height: controlSize)
                .accessibilityHidden(true)
        }
    }

    private var expandedBackButton: some View {
        PPMarketplaceCommandDockV3IconButton(
            symbol: store.isRightToLeft ? "chevron.right" : "chevron.left",
            accent: store.accentColor,
            size: controlSize,
            badge: 0,
            accessibilityLabel: PPMarketplaceText.localized("Back"),
            accessibilityHint: "",
            accessibilityIdentifier: "pp.marketplace.back",
            action: store.goBack
        )
    }

    @ViewBuilder
    private var cartControl: some View {
        if isActiveRepresentation {
            expandedCartButton
                .transition(.identity)
        } else {
            Color.clear.frame(width: controlSize, height: controlSize)
                .accessibilityHidden(true)
        }
    }

    private var expandedCartButton: some View {
        PPMarketplaceCommandDockV3IconButton(
            symbol: "bag",
            accent: store.accentColor,
            size: controlSize,
            badge: store.cartItemCount,
            accessibilityLabel: PPMarketplaceText.localized("Cart"),
            accessibilityHint: "",
            accessibilityIdentifier: "pp.marketplace.cart",
            action: store.openCart
        )
    }

    private func contextControl(alignment: HorizontalAlignment) -> some View {
        let textAlignment: TextAlignment = alignment == .center ? .center : .leading
        let frameAlignment: Alignment = alignment == .center ? .center : .leading

        return VStack(alignment: alignment, spacing: PPSpace.xs) {
            Text(store.navigationContext.title)
                .font(.custom("Beiruti-Bold", size: 25, relativeTo: .title2))
                .foregroundStyle(Color.ppTextPrimary)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 1)
                .minimumScaleFactor(0.86)
                .multilineTextAlignment(textAlignment)
                .frame(maxWidth: .infinity, alignment: frameAlignment)

            HStack(spacing: PPSpace.xs) {
                if store.isRefreshing {
                    ProgressView()
                        .tint(Color(uiColor: store.accentColor))
                        .frame(width: 14, height: 14)
                        .accessibilityLabel(PPMarketplaceText.localized("marketplace_refreshing"))
                }
                Text(contextResultCount)
                    .font(.custom("Beiruti-Regular", size: 15, relativeTo: .subheadline))
                    .foregroundStyle(Color.ppTextSecondary)
                    .lineLimit(1)
                    .accessibilityIdentifier("pp.marketplace.result-count")
            }
            .frame(maxWidth: .infinity, alignment: frameAlignment)
        }
        .frame(maxWidth: .infinity, minHeight: PPMarketplaceCommandDockV3Metrics.minimumTouchTarget, alignment: frameAlignment)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(store.contextAccessibilityLabel)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("pp.data.filters.smartDockedPill")
    }

    private var contextResultCount: String {
        switch store.currentSection.rawValue {
        case 1, 2:
            return PPMarketplaceText.formatted(
                "provider_storefront_items_count_marketplace_format",
                store.records.count
            )
        default:
            return store.resultCountText
        }
    }

    private var controlSize: CGFloat {
        dynamicTypeSize.isAccessibilitySize ? 52 : 44
    }

    private var maximumWidth: CGFloat {
        min(max(availableWidth, 0), horizontalSizeClass == .regular ? 840 : 620)
    }

    private var horizontalInset: CGFloat {
        horizontalSizeClass == .regular ? PPSpace.xxl : PPSpace.screenMargin
    }
}

// MARK: - Single-instance marketplace dock

@available(iOS 15.0, *)
struct PPMarketplaceCommandDockV3: View {
    @ObservedObject var store: PPMarketplaceDataViewStore
    let availableWidth: CGFloat
    @ObservedObject var pinState: PPMarketplaceDockPinState

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControlEnabled
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.scenePhase) private var scenePhase
    @Namespace private var sectionSelection

    var body: some View {
        VStack(spacing: 0) {
            sectionRail
                .padding(.top, PPSpace.xs)
            Rectangle()
                .fill(Color.ppSeparator.opacity(contrast == .increased ? 1 : 0.35))
                .frame(height: contrast == .increased ? 2 : 1)
                .accessibilityHidden(true)
            commandLine
                .padding(.horizontal, commandHorizontalInset)
                .padding(.vertical, PPSpace.xs)
                .clipped()
        }
        .frame(maxWidth: maximumWidth)
        .frame(maxWidth: .infinity)
        .background { PPMarketplaceUnifiedDeckSurface(accent: store.accentColor) }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color.ppSeparator.opacity(contrast == .increased ? 1 : 0.65))
                .frame(height: contrast == .increased ? 2 : 1)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(store.contextAccessibilityLabel)
    }

    // MARK: Persistent command row

    private var usesStackedCommands: Bool {
        PPMarketplaceCommandDockV3Metrics.usesStackedCommands(
            availableWidth: maximumWidth,
            accessibilitySize: dynamicTypeSize >= .xxLarge
        )
    }

    @ViewBuilder
    private var commandLine: some View {
        if usesStackedCommands {
            VStack(spacing: 0) {
                compactTaxonomyMenu
                    .frame(maxWidth: .infinity)
                if maximumWidth - 2 * commandHorizontalInset < 5 * controlWidth {
                    ScrollView(.horizontal, showsIndicators: true) {
                        commandIconRow
                    }
                } else {
                    commandIconRow
                }
            }
        } else {
            HStack(spacing: 0) {
                if pinState.isPinned {
                    compactBackControl
                        .transition(.identity)
                    compactTaxonomyMenu
                        .frame(maxWidth: .infinity)
                        .layoutPriority(1)
                        .transition(.identity)
                } else {
                    categoryLauncher
                        .frame(maxWidth: .infinity)
                        .layoutPriority(1)
                        .transition(.identity)
                }
                sortLauncher
                searchControl
                filterControl
                if pinState.isPinned {
                    compactCartControl
                        .transition(.identity)
                }
            }
            // Only the command row reflows; the pinned header and catalog
            // never receive an animation transaction from scrolling.
            .frame(height: controlHeight)
            .clipped()
            .animation(
                interactionMotionIsDisabled ? nil : .easeOut(duration: PPMarketplaceCommandDockV3Metrics.handoffDuration),
                value: pinState.isPinned
            )
        }
    }

    private var commandIconRow: some View {
        HStack(spacing: 0) {
            if pinState.isPinned {
                compactBackControl
                    .transition(.identity)
            }
            Spacer(minLength: 0)
            sortLauncher
            searchControl
            filterControl
            if pinState.isPinned {
                compactCartControl
                    .transition(.identity)
            }
        }
        .frame(minHeight: controlHeight)
        .animation(
            interactionMotionIsDisabled ? nil : .easeOut(duration: PPMarketplaceCommandDockV3Metrics.handoffDuration),
            value: pinState.isPinned
        )
    }

    // Both taxonomy levels remain available when the deck is pinned.
    private var compactTaxonomyMenu: some View {
        Menu {
            Button(action: store.beginCategoryEditing) {
                Label(PPMarketplaceText.localized("marketplace_category_title"),
                      systemImage: "pawprint")
            }
            Menu {
                mainKindMenuItems
            } label: {
                Label(resolvedSpeciesTitle, systemImage: "pawprint")
            }
            .accessibilityIdentifier(PPMarketplaceCommandDockV3Accessibility.speciesIdentifier)
            Menu {
                subKindMenuItems
            } label: {
                Label(resolvedBreedTitle, systemImage: "tag")
            }
            .accessibilityIdentifier(PPMarketplaceCommandDockV3Accessibility.breedIdentifier)
        } label: {
            HStack(spacing: PPSpace.xxs) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(pinState.isPinned ? "\(resolvedSpeciesTitle) · \(resolvedBreedTitle)" : resolvedSpeciesTitle)
                        .font(.custom("Beiruti-Medium", size: 17, relativeTo: .body))
                        .foregroundStyle(Color.ppTextPrimary)
                        .lineLimit(2)
                        .minimumScaleFactor(0.9)
                    HStack(spacing: PPSpace.xxs) {
                        if pinState.isPinned && store.isRefreshing {
                            ProgressView()
                                .tint(Color(uiColor: store.accentColor))
                                .frame(width: 12, height: 12)
                                .accessibilityHidden(true)
                        }
                        Text(pinState.isPinned ? store.resultCountText : resolvedBreedTitle)
                            .font(.custom("Beiruti-Regular", size: 14, relativeTo: .footnote))
                            .foregroundStyle(Color.ppTextSecondary)
                            .lineLimit(1)
                            .accessibilityIdentifier(pinState.isPinned ? "pp.marketplace.result-count" : "pp.marketplace.context.breed")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.down")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.ppTextSecondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, PPSpace.xs)
            .frame(minHeight: controlHeight)
            .contentShape(Rectangle())
        }
        .menuOrderFixedCompat()
        .buttonStyle(.plain)
        .disabled(store.isReplacingContext)
        .accessibilityLabel("\(resolvedSpeciesTitle), \(resolvedBreedTitle)")
        .accessibilityValue(pinState.isPinned ? store.resultCountText : "")
        .accessibilityHint(PPMarketplaceText.localized("marketplace_category_open_hint"))
        .accessibilityIdentifier(PPMarketplaceCommandDockV3Accessibility.compactTaxonomyIdentifier)
    }

    private var compactBackControl: some View {
        PPMarketplaceCommandDockV3IconButton(
            symbol: store.isRightToLeft ? "chevron.right" : "chevron.left",
            accent: store.accentColor,
            size: controlWidth,
            badge: 0,
            accessibilityLabel: PPMarketplaceText.localized("Back"),
            accessibilityHint: "",
            accessibilityIdentifier: "pp.marketplace.back.compact",
            action: store.goBack
        )
    }

    private var compactCartControl: some View {
        PPMarketplaceCommandDockV3IconButton(
            symbol: "bag",
            accent: store.accentColor,
            size: controlWidth,
            badge: store.cartItemCount,
            accessibilityLabel: PPMarketplaceText.localized("Cart"),
            accessibilityHint: "",
            accessibilityIdentifier: "pp.marketplace.cart.compact",
            action: store.openCart
        )
    }

    private var categoryLauncher: some View {
        HStack(spacing: 0) {
            mainKindLauncher
            subKindLauncher
        }
        .frame(maxWidth: .infinity, minHeight: controlHeight)
        .disabled(store.isReplacingContext)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(PPMarketplaceCommandDockV3Accessibility.taxonomyIdentifier)
    }

    private var sortGroup: PPFilterGroup? {
        store.currentFilterState.groups.first {
            $0.filterID == PPFilterIDSort || $0.filterID == "sort"
        }
    }

    @ViewBuilder
    private var sortLauncher: some View {
        if let group = sortGroup {
            Menu {
                ForEach(group.options, id: \.value) { option in
                    Button {
                        performSelectionTransition {
                            store.applyQuickFilter(groupID: group.filterID, value: option.value)
                        }
                    } label: {
                        if option.value == group.selectedValue {
                            Label {
                                Text(option.title)
                                    .font(.custom("Beiruti-Medium", size: 15, relativeTo: .body))
                            } icon: {
                                Image(systemName: "checkmark")
                            }
                        } else {
                            Text(option.title)
                                .font(.custom("Beiruti-Medium", size: 15, relativeTo: .body))
                        }
                    }
                }
            } label: {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(Color.ppTextPrimary)
                    .frame(
                        width: controlWidth,
                        height: controlHeight
                    )
                    .contentShape(Rectangle())
            }
            .menuOrderFixedCompat()
            .buttonStyle(.plain)
            .disabled(store.isReplacingContext)
            .accessibilityLabel(group.title)
            .accessibilityValue(resolvedFilterTitle(group))
            .accessibilityIdentifier("pp.marketplace.sort")
        }
    }

    private var mainKindLauncher: some View {
        Menu {
            mainKindMenuItems
        } label: {
            taxonomySegment(title: resolvedSpeciesTitle, isPrimary: true)
            .accessibilityIdentifier(
                PPMarketplaceCommandDockV3Accessibility.speciesIdentifier
            )
        }
        .menuOrderFixedCompat()
        .buttonStyle(.plain)
        .accessibilityLabel(
            PPMarketplaceText.formatted(
                "marketplace_category_main_kind_format",
                resolvedSpeciesTitle
            )
        )
        .accessibilityHint(
            PPMarketplaceText.localized("marketplace_category_open_hint")
        )
        .accessibilityInputLabels([resolvedSpeciesTitle])
        .accessibilityIdentifier(
            PPMarketplaceCommandDockV3Accessibility.speciesIdentifier
        )
    }

    private var subKindLauncher: some View {
        Menu {
            subKindMenuItems
        } label: {
            taxonomySegment(title: resolvedBreedTitle, isPrimary: false)
        }
        .menuOrderFixedCompat()
        .buttonStyle(.plain)
        .accessibilityLabel(
            PPMarketplaceText.formatted(
                "marketplace_category_subkind_format",
                resolvedBreedTitle
            )
        )
        .accessibilityHint(
            PPMarketplaceText.localized("marketplace_category_open_hint")
        )
        .accessibilityInputLabels([resolvedBreedTitle])
        .accessibilityIdentifier(
            PPMarketplaceCommandDockV3Accessibility.breedIdentifier
        )
    }

    @ViewBuilder
    private var mainKindMenuItems: some View {
        ForEach(store.mainKindChoices) { choice in
            Button {
                performSelectionTransition {
                    store.applyMainKindShortcut(choice)
                }
            } label: {
                if choice.id == store.currentMainKindID {
                    Label {
                        Text(choice.title)
                            .font(.custom("Beiruti-Medium", size: 15, relativeTo: .body))
                    } icon: {
                        Image(systemName: "checkmark")
                    }
                } else {
                    Text(choice.title)
                        .font(.custom("Beiruti-Medium", size: 15, relativeTo: .body))
                }
            }
        }
    }

    @ViewBuilder
    private var subKindMenuItems: some View {
        ForEach(store.subKindChoices) { choice in
            Button {
                performSelectionTransition {
                    store.applySubKindShortcut(choice)
                }
            } label: {
                if choice.id == store.currentSubKindID {
                    Label {
                        Text(choice.title)
                            .font(.custom("Beiruti-Medium", size: 15, relativeTo: .body))
                    } icon: {
                        Image(systemName: "checkmark")
                    }
                } else {
                    Text(choice.title)
                        .font(.custom("Beiruti-Medium", size: 15, relativeTo: .body))
                }
            }
        }
    }

    private func taxonomySegment(title: String, isPrimary: Bool) -> some View {
        HStack(spacing: PPSpace.xxs) {
            Text(title)
                .font(isPrimary ? .custom("Beiruti-Medium", size: 18, relativeTo: .body) : .custom("Beiruti-Regular", size: 17, relativeTo: .body))
                .foregroundStyle(isPrimary ? Color.ppTextPrimary : Color.ppTextSecondary)
                .lineLimit(2)
                .minimumScaleFactor(0.9)
                .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.down")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.ppTextSecondary)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, PPSpace.xs)
        .frame(maxWidth: .infinity, minHeight: controlHeight)
        .contentShape(Rectangle())
    }

    private var searchControl: some View {
        Button(action: store.openSearch) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(Color.ppTextPrimary)
                .frame(width: controlWidth, height: controlHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(contextualSearchTitle)
        .accessibilityHint(PPMarketplaceText.localized("marketplace_search_hint"))
        .accessibilityIdentifier("pp.marketplace.search")
    }

    private var filterControl: some View {
        Menu {
            refinementMenuContent
        } label: {
            ZStack(alignment: .topTrailing) {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(store.activeFilterCount > 0 ? Color(uiColor: store.accentColor) : Color.ppTextPrimary)
                    .frame(width: controlWidth, height: controlHeight)

                if store.activeFilterCount > 0 {
                    Text(String(min(store.activeFilterCount, 99)))
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Color(uiColor: store.accentColor))
                        .padding(.trailing, 2)
                        .padding(.top, 2)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .menuOrderFixedCompat()
        .buttonStyle(.plain)
        .disabled(store.isReplacingContext)
        .accessibilityLabel(PPMarketplaceText.localized("filterPPAction"))
        .accessibilityValue(store.activeFilterCount > 0 ? "\(store.activeFilterCount)" : "")
        .accessibilityHint(PPMarketplaceText.localized("marketplace_filters_open_hint"))
        .accessibilityIdentifier("pp.marketplace.filters")
    }

    @ViewBuilder
    private var refinementMenuContent: some View {
        Button(action: store.beginFilterEditing) {
            Label(
                PPMarketplaceText.localized("filterPPAction"),
                systemImage: "slider.horizontal.3"
            )
        }

        Section(PPMarketplaceText.localized("marketplace_category_title")) {
            Button(action: store.beginCategoryEditing) {
                Label(
                    PPMarketplaceText.localized("marketplace_category_title"),
                    systemImage: "pawprint.fill"
                )
            }

            Menu {
                mainKindMenuItems
            } label: {
                Label(resolvedSpeciesTitle, systemImage: "pawprint.fill")
            }
            .accessibilityLabel(
                PPMarketplaceText.formatted(
                    "marketplace_category_main_kind_format",
                    resolvedSpeciesTitle
                )
            )

            Menu {
                subKindMenuItems
            } label: {
                Label(resolvedBreedTitle, systemImage: "tag.fill")
            }
            .accessibilityLabel(
                PPMarketplaceText.formatted(
                    "marketplace_category_subkind_format",
                    resolvedBreedTitle
                )
            )
        }

        ForEach(store.currentFilterState.groups, id: \.filterID) { group in
            if group.filterID == PPFilterIDMedicineCategory {
                medicineCategoryMenu(group: group)
            } else {
                Menu {
                    ForEach(group.options, id: \.value) { option in
                        Button {
                            performSelectionTransition {
                                store.applyQuickFilter(
                                    groupID: group.filterID,
                                    value: option.value
                                )
                            }
                        } label: {
                            if option.value == group.selectedValue {
                                Label {
                                    Text(option.title)
                                        .font(.custom("Beiruti-Medium", size: 15, relativeTo: .body))
                                } icon: {
                                    Image(systemName: "checkmark")
                                }
                            } else {
                                Text(option.title)
                                    .font(.custom("Beiruti-Medium", size: 15, relativeTo: .body))
                            }
                        }
                    }
                } label: {
                    Label(
                        resolvedFilterTitle(group),
                        systemImage: group.chipIconName ?? "slider.horizontal.3"
                    )
                }
                .accessibilityLabel(group.title)
                .accessibilityValue(resolvedFilterTitle(group))
                .accessibilityIdentifier("pp.marketplace.filter.\(group.filterID)")
            }
        }

        if store.bridge.sectionSupportsProviderFilter(store.currentSection),
           !store.providerOptions.isEmpty {
            Button(action: store.presentProviderFilter) {
                Label(resolvedProviderTitle, systemImage: "storefront.fill")
            }
            .accessibilityIdentifier("pp.marketplace.provider")
        }

        Divider()

        ForEach(PPMarketplaceLayout.allCases) { layout in
            Button {
                performSelectionTransition {
                    store.selectLayout(layout)
                }
            } label: {
                if layout == store.layout {
                    Label(
                        PPMarketplaceText.localized(layout.titleKey),
                        systemImage: "checkmark"
                    )
                } else {
                    Label(
                        PPMarketplaceText.localized(layout.titleKey),
                        systemImage: layout.iconName
                    )
                }
            }
        }
    }

    @ViewBuilder
    private func medicineCategoryMenu(group: PPFilterGroup) -> some View {
        let currentGroupValue = store.currentFilterState.value(forFilterID: PPFilterIDMedicineGroup)
        let visibleOptions: [PPFilterOption] = {
            if currentGroupValue == PPFilterMedicineGroup.veterinaryMedicines.rawValue {
                return group.options.filter { $0.value == 0 || ($0.value >= 1 && $0.value <= 12) }
            } else if currentGroupValue == PPFilterMedicineGroup.petCare.rawValue {
                return group.options.filter { $0.value == 0 || ($0.value >= 13 && $0.value <= 22) }
            }
            return group.options
        }()

        Menu {
            if currentGroupValue == PPFilterMedicineGroup.all.rawValue {
                if let allOption = group.options.first(where: { $0.value == 0 }) {
                    Button {
                        performSelectionTransition {
                            store.applyQuickFilter(groupID: group.filterID, value: 0)
                        }
                    } label: {
                        if group.selectedValue == 0 {
                            Label {
                                Text(allOption.title)
                                    .font(.custom("Beiruti-Medium", size: 15, relativeTo: .body))
                            } icon: {
                                Image(systemName: "checkmark")
                            }
                        } else {
                            Text(allOption.title)
                                .font(.custom("Beiruti-Medium", size: 15, relativeTo: .body))
                        }
                    }
                }

                Section(PPMarketplaceText.localized("MedicineCare_Group_Medicines")) {
                    ForEach(group.options.filter { $0.value >= 1 && $0.value <= 12 }, id: \.value) { option in
                        Button {
                            performSelectionTransition {
                                store.applyQuickFilter(groupID: group.filterID, value: option.value)
                            }
                        } label: {
                            if option.value == group.selectedValue {
                                Label {
                                    Text(option.title)
                                        .font(.custom("Beiruti-Medium", size: 15, relativeTo: .body))
                                } icon: {
                                    Image(systemName: "checkmark")
                                }
                            } else {
                                Text(option.title)
                                    .font(.custom("Beiruti-Medium", size: 15, relativeTo: .body))
                            }
                        }
                    }
                }

                Section(PPMarketplaceText.localized("MedicineCare_Group_Care")) {
                    ForEach(group.options.filter { $0.value >= 13 && $0.value <= 22 }, id: \.value) { option in
                        Button {
                            performSelectionTransition {
                                store.applyQuickFilter(groupID: group.filterID, value: option.value)
                            }
                        } label: {
                            if option.value == group.selectedValue {
                                Label {
                                    Text(option.title)
                                        .font(.custom("Beiruti-Medium", size: 15, relativeTo: .body))
                                } icon: {
                                    Image(systemName: "checkmark")
                                }
                            } else {
                                Text(option.title)
                                    .font(.custom("Beiruti-Medium", size: 15, relativeTo: .body))
                            }
                        }
                    }
                }
            } else {
                ForEach(visibleOptions, id: \.value) { option in
                    Button {
                        performSelectionTransition {
                            store.applyQuickFilter(groupID: group.filterID, value: option.value)
                        }
                    } label: {
                        if option.value == group.selectedValue {
                            Label {
                                Text(option.title)
                                    .font(.custom("Beiruti-Medium", size: 15, relativeTo: .body))
                            } icon: {
                                Image(systemName: "checkmark")
                            }
                        } else {
                            Text(option.title)
                                .font(.custom("Beiruti-Medium", size: 15, relativeTo: .body))
                        }
                    }
                }
            }
        } label: {
            Label(
                resolvedFilterTitle(group),
                systemImage: group.chipIconName ?? "slider.horizontal.3"
            )
        }
        .menuOrderFixedCompat()
        .buttonStyle(.plain)
        .disabled(store.isReplacingContext)
        .accessibilityLabel(group.title)
        .accessibilityValue(resolvedFilterTitle(group))
        .accessibilityIdentifier("pp.marketplace.filter.\(group.filterID)")
    }

    // MARK: Marketplace section route

    private var sectionRail: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: PPSpace.sm) {
                    ForEach(store.sections) { descriptor in
                        sectionButton(descriptor)
                            .id(descriptor.rawValue)
                    }
                }
                .padding(.horizontal, horizontalInset)
                .animation(
                    interactionMotionIsDisabled ? nil : .easeInOut(duration: 0.18),
                    value: store.currentSection.rawValue
                )
            }
            .onAppear {
                revealCurrentSection(using: proxy, animated: false)
            }
            .onChange(of: store.currentSection.rawValue) { _ in
                revealCurrentSection(using: proxy, animated: true)
            }
        }
        .frame(minHeight: PPMarketplaceCommandDockV3Metrics.sectionHeight)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(PPMarketplaceText.localized("marketplace_browse_controls"))
    }

    private func sectionButton(
        _ descriptor: PPMarketplaceSectionDescriptor
    ) -> some View {
        let selected = descriptor.rawValue == store.currentSection.rawValue
        let title = PPMarketplaceText.localized(descriptor.titleKey)

        return Button(action: {
            performSelectionTransition {
                store.selectSection(descriptor)
            }
        }) {
            HStack(spacing: PPSpace.xs) {
                Image(systemName: descriptor.iconName)
                    .font(.system(size: 16, weight: selected ? .semibold : .regular))
                    .accessibilityHidden(true)

                Text(title)
                    .font(selected ? .custom("Beiruti-Bold", size: 18, relativeTo: .body) : .custom("Beiruti-Medium", size: 18, relativeTo: .body))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)

                if selected && differentiateWithoutColor {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .bold))
                        .transition(
                            interactionMotionIsDisabled
                                ? .identity
                                : .opacity.combined(with: .scale(scale: 0.82))
                        )
                        .accessibilityHidden(true)
                }
            }
            .animation(
                interactionMotionIsDisabled
                    ? nil
                    : .spring(response: 0.28, dampingFraction: 0.88),
                value: selected
            )
            .foregroundStyle(selected ? Color(uiColor: store.accentColor) : Color.ppTextSecondary)
            .padding(.horizontal, sectionHorizontalInset)
            .frame(minHeight: PPMarketplaceCommandDockV3Metrics.sectionHeight)
            .overlay(alignment: .bottom) {
                if selected {
                    sectionSelectionIndicator
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(store.isReplacingContext)
        .accessibilityLabel(title)
        .accessibilityHint(PPMarketplaceText.localized("marketplace_section_select_hint"))
        .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
        .accessibilityIdentifier("pp.marketplace.section.\(descriptor.rawValue)")
    }

    @ViewBuilder
    private var sectionSelectionIndicator: some View {
        if interactionMotionIsDisabled {
            sectionSelectionMark
        } else {
            sectionSelectionMark
                .matchedGeometryEffect(
                    id: "marketplace.section.selection",
                    in: sectionSelection
                )
        }
    }

    private var sectionSelectionMark: some View {
        Capsule(style: .continuous)
            .fill(contrast == .increased ? Color.ppTextPrimary : Color(uiColor: store.accentColor))
            .frame(height: contrast == .increased ? 3 : 2)
            .accessibilityHidden(true)
    }

    private func performSelectionTransition(_ action: () -> Void) {
        // Catalog transitions are owned by the committed content revision.
        // Do not animate the entire store mutation or the pinned deck layout.
        action()
    }

    private func revealCurrentSection(
        using proxy: ScrollViewProxy,
        animated: Bool
    ) {
        let reveal = {
            proxy.scrollTo(
                store.currentSection.rawValue,
                anchor: nil
            )
        }

        let animation: Animation? = (
            animated
            && !reduceMotion
            && !voiceOverEnabled
            && !switchControlEnabled
            && scenePhase == .active
        ) ? .easeInOut(duration: 0.18) : nil

        withAnimation(animation, reveal)
    }

    // MARK: Resolved copy and values

    private var contextualSearchTitle: String {
        PPMarketplaceText.formatted(
            "marketplace_header_search_format",
            store.navigationContext.title
        )
    }

    private var resolvedSpeciesTitle: String {
        let value = store.currentMainKindTitle.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        return value.isEmpty ? PPMarketplaceText.localized("All") : value
    }

    private var resolvedBreedTitle: String {
        let value = store.currentSubKindTitle.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        return value.isEmpty
            ? PPMarketplaceText.localized("data_nav_all_breed")
            : value
    }

    private func resolvedFilterTitle(_ group: PPFilterGroup) -> String {
        guard group.isActive(),
              let selected = group.options.first(where: {
                  $0.value == group.selectedValue
              }) else {
            return group.title
        }
        return selected.title
    }

    private var resolvedProviderTitle: String {
        guard let providerID = store.selectedProviderID,
              let provider = store.providerOptions.first(where: {
                  $0.providerID == providerID
              }) else {
            return PPMarketplaceText.localized("dataview_filter_by_provider")
        }
        return provider.title
    }

    // MARK: Responsive geometry

    private var controlHeight: CGFloat {
        PPMarketplaceCommandDockV3Metrics.commandHeight(
            accessibilitySize: dynamicTypeSize.isAccessibilitySize
        )
    }

    private var controlWidth: CGFloat {
        PPMarketplaceCommandDockV3Metrics.commandWidth(
            accessibilitySize: dynamicTypeSize.isAccessibilitySize
        )
    }

    private var commandHorizontalInset: CGFloat {
        horizontalSizeClass == .regular ? PPSpace.xxl : PPSpace.sm
    }

    private var sectionHorizontalInset: CGFloat {
        dynamicTypeSize.isAccessibilitySize ? PPSpace.sm : PPSpace.xs
    }

    private var maximumWidth: CGFloat {
        min(max(availableWidth, 0), horizontalSizeClass == .regular ? 840 : 620)
    }

    private var horizontalInset: CGFloat {
        horizontalSizeClass == .regular ? PPSpace.xxl : PPSpace.screenMargin
    }

    private var interactionMotionIsDisabled: Bool {
        reduceMotion || switchControlEnabled || voiceOverEnabled || scenePhase != .active
    }
}

// MARK: - Controls and materials

@available(iOS 15.0, *)
private struct PPMarketplaceCommandDockV3IconButton: View {
    let symbol: String
    let accent: UIColor
    let size: CGFloat
    let badge: Int
    let accessibilityLabel: String
    let accessibilityHint: String
    let accessibilityIdentifier: String
    let action: () -> Void

    private var accentColor: Color {
        Color(uiColor: accent)
    }

    private var badgeForegroundColor: Color {
        PPMarketplaceAccentPalette(accent: accent).onAccent
    }

    private var iconFontSize: CGFloat {
        size >= 50 ? 21 : 19
    }

    private var badgeText: String {
        String(min(badge, 99))
    }

    private var accessibilityBadgeValue: String {
        badge > 0 ? "\(badge)" : ""
    }

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                iconView
                badgeView
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint(accessibilityHint)
        .accessibilityValue(accessibilityBadgeValue)
        .accessibilityIdentifier(accessibilityIdentifier)
    }

    private var iconView: some View {
        Image(systemName: symbol)
            .font(.system(size: iconFontSize, weight: .semibold))
            .foregroundStyle(Color.ppTextPrimary)
            .frame(width: size, height: size)
    }

    @ViewBuilder
    private var badgeView: some View {
        if badge > 0 {
            Text(badgeText)
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .foregroundStyle(badgeForegroundColor)
                .frame(minWidth: 15, minHeight: 15)
                .background(accentColor, in: Capsule(style: .continuous))
                .offset(y: 1)
                .accessibilityHidden(true)
        }
    }
}

@available(iOS 15.0, *)
private extension View {
    @ViewBuilder
    func menuOrderFixedCompat() -> some View {
        if #available(iOS 16.0, *) {
            self.menuOrder(.fixed)
        } else {
            self
        }
    }
}
