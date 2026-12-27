import SwiftUI

@available(iOS 15.0, *)
struct PPMarketplaceCategorySheet: View {
    @ObservedObject var store: PPMarketplaceDataViewStore

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControlEnabled
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.scenePhase) private var scenePhase

    private var isMotionDisabled: Bool {
        reduceMotion || switchControlEnabled || voiceOverEnabled || scenePhase != .active
    }

    var body: some View {
        VStack(spacing: 0) {
            navigationBar
                .zIndex(2)

            ZStack(alignment: .bottom) {
                Color.ppMarketplaceCanvas
                    .ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: PPSpace.xl) {
                        categoryIdentity

                        PPMarketplaceCategoryChoiceGroup(
                            title: PPMarketplaceText.localized(
                                "marketplace_category_main_kind_title"
                            ),
                            icon: "pawprint.fill",
                            choices: store.mainKindChoices.map {
                                PPMarketplaceCategoryChoice(
                                    id: $0.id,
                                    title: $0.title
                                )
                            },
                            selectedID: store.categoryDraftMainKindID,
                            accent: store.accentColor,
                            select: { selected in
                                guard let choice = store.mainKindChoices.first(
                                    where: { $0.id == selected.id }
                                ) else {
                                    return
                                }
                                store.selectCategoryMainKind(choice)
                            }
                        )

                        PPMarketplaceCategoryChoiceGroup(
                            title: PPMarketplaceText.localized(
                                "marketplace_category_subkind_title"
                            ),
                            icon: "circle.hexagongrid.fill",
                            choices: store.categoryDraftSubKindChoices.map {
                                PPMarketplaceCategoryChoice(
                                    id: $0.id,
                                    title: $0.title
                                )
                            },
                            selectedID: store.categoryDraftSubKindID,
                            accent: store.accentColor,
                            select: { selected in
                                guard let choice = store.categoryDraftSubKindChoices.first(
                                    where: { $0.id == selected.id }
                                ) else {
                                    return
                                }
                                store.selectCategorySubKind(choice)
                            }
                        )

                        Color.clear
                            .frame(
                                height: dynamicTypeSize.isAccessibilitySize
                                    ? 196
                                    : 116
                            )
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, PPSpace.screenMargin)
                    .padding(.top, PPSpace.base)
                }

                categoryActionBar
            }
        }
        .environment(
            \.layoutDirection,
            store.isRightToLeft ? .rightToLeft : .leftToRight
        )
    }

    private var navigationBar: some View {
        HStack(spacing: PPSpace.sm) {
            Button {
                store.cancelCategoryEditing()
            } label: {
                Text(PPMarketplaceText.localized("cancel"))
                    .font(HomeFont.bold(14))
                    .foregroundStyle(Color.ppMarketplaceTextPrimary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .frame(minWidth: 44, minHeight: 44)
                    .ppNavigationControlSurface()
            }
            .buttonStyle(.plain)

            Spacer(minLength: PPSpace.xs)

            Text(PPMarketplaceText.localized("marketplace_category_title"))
                .font(HomeFont.bold(17))
                .foregroundStyle(Color.ppMarketplaceTextPrimary)
                .lineLimit(1)

            Spacer(minLength: PPSpace.xs)

            Color.clear
                .frame(width: 58, height: 44)
        }
        .padding(.horizontal, PPSpace.screenMargin)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background(
            Color.ppMarketplaceSurface
                .ignoresSafeArea(edges: .top)
                .overlay(Divider(), alignment: .bottom)
        )
    }

    private var categoryIdentity: some View {
        HStack(alignment: .top, spacing: PPSpace.md) {
            Image(systemName: "square.grid.2x2.fill")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(Color(uiColor: store.accentColor))
                .frame(width: 44, height: 44)
                .background(
                    Color(uiColor: store.accentColor).opacity(0.11),
                    in: RoundedRectangle(
                        cornerRadius: PPCorner.small,
                        style: .continuous
                    )
                )
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: PPSpace.xs) {
                Text(
                    PPMarketplaceText.localized(
                        "marketplace_category_sheet_subtitle"
                    )
                )
                .font(HomeFont.subheadline())
                .foregroundStyle(Color.ppMarketplaceTextSecondary)
                .fixedSize(horizontal: false, vertical: true)

                Text(
                    PPMarketplaceText.formatted(
                        "marketplace_category_main_kind_format",
                        categoryDraftMainKindTitle
                    )
                )
                .id("cat-main-\(store.categoryDraftMainKindID)")
                .transition(isMotionDisabled ? .identity : .opacity)
                .font(HomeFont.headline())
                .foregroundStyle(Color.ppMarketplaceTextPrimary)
                .fixedSize(horizontal: false, vertical: true)

                Text(
                    PPMarketplaceText.formatted(
                        "marketplace_category_subkind_format",
                        categoryDraftSubKindTitle
                    )
                )
                .id("cat-sub-\(store.categoryDraftSubKindID)")
                .transition(isMotionDisabled ? .identity : .opacity)
                .font(HomeFont.footnote())
                .foregroundStyle(Color.ppMarketplaceTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
            }
            .animation(
                isMotionDisabled ? nil : .spring(response: 0.24, dampingFraction: 0.86),
                value: "\(store.categoryDraftMainKindID)|\(store.categoryDraftSubKindID)"
            )
        }
        .padding(PPSpace.base)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Color.ppMarketplaceSurface,
            in: RoundedRectangle(
                cornerRadius: PPCorner.card,
                style: .continuous
            )
        )
        .overlay {
            RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous)
                .strokeBorder(
                    Color.ppMarketplaceSeparator.opacity(0.20),
                    lineWidth: 1
                )
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var categoryActionBar: some View {
        VStack(spacing: PPSpace.sm) {
            Divider()

            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(spacing: PPSpace.sm) {
                        clearCategoryButton
                        applyCategoryButton
                    }
                } else {
                    HStack(spacing: PPSpace.md) {
                        clearCategoryButton
                        applyCategoryButton
                    }
                }
            }
        }
        .padding(.horizontal, PPSpace.screenMargin)
        .padding(.bottom, PPSpace.sm)
        .background(.ultraThinMaterial)
    }

    private var clearCategoryButton: some View {
        Button(action: store.clearCategoryDraft) {
            Text(
                PPMarketplaceText.localized("marketplace_category_clear")
            )
            .font(HomeFont.bold(16))
            .foregroundStyle(Color(uiColor: store.accentColor))
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(
                Color.ppMarketplaceSurface,
                in: RoundedRectangle(
                    cornerRadius: PPCorner.medium,
                    style: .continuous
                )
            )
            .overlay {
                RoundedRectangle(
                    cornerRadius: PPCorner.medium,
                    style: .continuous
                )
                .strokeBorder(
                    Color(uiColor: store.accentColor).opacity(0.34),
                    lineWidth: 1
                )
            }
            .contentShape(
                RoundedRectangle(
                    cornerRadius: PPCorner.medium,
                    style: .continuous
                )
            )
        }
        .buttonStyle(.plain)
        .accessibilityHint(
            PPMarketplaceText.localized("marketplace_category_clear_hint")
        )
    }

    private var applyCategoryButton: some View {
        Button(action: store.applyCategoryDraft) {
            Text(
                PPMarketplaceText.localized("marketplace_category_apply")
            )
            .font(HomeFont.bold(16))
            .foregroundStyle(store.accentPalette.onAccent)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(
                store.accentPalette.fill,
                in: RoundedRectangle(
                    cornerRadius: PPCorner.medium,
                    style: .continuous
                )
            )
            .contentShape(
                RoundedRectangle(
                    cornerRadius: PPCorner.medium,
                    style: .continuous
                )
            )
        }
        .buttonStyle(.plain)
        .accessibilityHint(
            PPMarketplaceText.localized("marketplace_category_apply_hint")
        )
    }

    private var categoryDraftMainKindTitle: String {
        store.mainKindChoices.first(where: {
            $0.id == store.categoryDraftMainKindID
        })?.title ?? store.currentMainKindTitle
    }

    private var categoryDraftSubKindTitle: String {
        store.categoryDraftSubKindChoices.first(where: {
            $0.id == store.categoryDraftSubKindID
        })?.title ?? store.currentSubKindTitle
    }
}

@available(iOS 15.0, *)
private struct PPMarketplaceCategoryChoice: Identifiable {
    let id: Int
    let title: String
}

@available(iOS 15.0, *)
private struct PPMarketplaceCategoryChoiceGroup: View {
    let title: String
    let icon: String
    let choices: [PPMarketplaceCategoryChoice]
    let selectedID: Int
    let accent: UIColor
    let select: (PPMarketplaceCategoryChoice) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControlEnabled
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: PPSpace.md) {
            Label {
                Text(title)
                    .font(HomeFont.title2())
                    .foregroundStyle(Color.ppMarketplaceTextPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Color(uiColor: accent))
            }
            .accessibilityAddTraits(.isHeader)

            if choices.isEmpty {
                Text(
                    PPMarketplaceText.localized(
                        "marketplace_category_no_subkinds"
                    )
                )
                .font(HomeFont.subheadline())
                .foregroundStyle(Color.ppMarketplaceTextSecondary)
                .padding(PPSpace.md)
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                .background(
                    Color(uiColor: .tertiarySystemBackground),
                    in: RoundedRectangle(
                        cornerRadius: PPCorner.small,
                        style: .continuous
                    )
                )
            } else {
                LazyVStack(spacing: PPSpace.sm) {
                    ForEach(choices) { choice in
                        choiceButton(choice)
                            .transition(
                                selectionMotionIsDisabled
                                    ? .identity
                                    : .opacity.combined(with: .scale(scale: 0.96))
                            )
                    }
                }
                .animation(
                    selectionMotionIsDisabled ? nil : .spring(response: 0.26, dampingFraction: 0.88),
                    value: choices.map(\.id)
                )
            }
        }
        .padding(PPSpace.base)
        .background(
            Color.ppMarketplaceSurface,
            in: RoundedRectangle(
                cornerRadius: PPCorner.card,
                style: .continuous
            )
        )
        .overlay {
            RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous)
                .strokeBorder(
                    Color.ppMarketplaceSeparator.opacity(0.18),
                    lineWidth: 1
                )
        }
    }

    private func choiceButton(
        _ choice: PPMarketplaceCategoryChoice
    ) -> some View {
        let selected = choice.id == selectedID
        return Button {
            select(choice)
        } label: {
            HStack(spacing: PPSpace.sm) {
                Text(choice.title)
                    .font(HomeFont.bold(15))
                    .foregroundStyle(
                        selected
                            ? Color(uiColor: accent)
                            : Color.ppMarketplaceTextPrimary
                    )
                    .multilineTextAlignment(.leading)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: PPSpace.sm)

                Image(
                    systemName: selected
                        ? "checkmark.circle.fill"
                        : "circle"
                )
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(
                    selected
                        ? Color(uiColor: accent)
                        : Color.ppMarketplaceTextSecondary
                )
                .accessibilityHidden(true)
            }
            .padding(.horizontal, PPSpace.md)
            .padding(.vertical, PPSpace.sm)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .background(
                selected
                    ? Color(uiColor: accent).opacity(0.10)
                    : Color(uiColor: .tertiarySystemBackground),
                in: RoundedRectangle(
                    cornerRadius: PPCorner.small,
                    style: .continuous
                )
            )
            .overlay {
                RoundedRectangle(
                    cornerRadius: PPCorner.small,
                    style: .continuous
                )
                .strokeBorder(
                    selected
                        ? Color(uiColor: accent).opacity(0.50)
                        : Color.ppMarketplaceSeparator.opacity(0.16),
                    lineWidth: selected ? 1.5 : 1
                )
            }
            .contentShape(
                RoundedRectangle(
                    cornerRadius: PPCorner.small,
                    style: .continuous
                )
            )
            .animation(
                selectionMotionIsDisabled
                    ? nil
                    : .spring(response: 0.24, dampingFraction: 0.86),
                value: selected
            )
        }
        .buttonStyle(PPMarketplaceScaleButtonStyle())
        .accessibilityValue(
            PPMarketplaceText.localized(
                selected
                    ? "marketplace_selected"
                    : "marketplace_not_selected"
            )
        )
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var selectionMotionIsDisabled: Bool {
        reduceMotion || switchControlEnabled || voiceOverEnabled || scenePhase != .active
    }
}

@available(iOS 15.0, *)
struct PPMarketplaceFilterSheet: View {
    @ObservedObject var store: PPMarketplaceDataViewStore

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    private var activeDraftCount: Int {
        store.filterDraft?.activeFilterCount() ?? 0
    }

    private var waitingForResults: Bool {
        store.loadState == .loading || store.isRefreshing
    }

    private var showsCount: Bool {
        !waitingForResults && (store.loadState == .content || store.loadState == .empty)
    }

    private var context: String {
        var parts = [
            PPMarketplaceText.localized(store.currentSectionDescriptor.titleKey),
            store.currentMainKindTitle
        ]
        if store.currentSubKindID != 0 { parts.append(store.currentSubKindTitle) }
        if let providerID = store.selectedProviderID,
           let provider = store.providerOptions.first(where: { $0.providerID == providerID }) {
            parts.append(provider.title)
        }
        if showsCount { parts.append(store.resultCountText) }
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var body: some View {
        GeometryReader { proxy in
            let inlineActions = dynamicTypeSize.isAccessibilitySize ||
                verticalSizeClass == .compact || proxy.size.height < 340
            VStack(spacing: 0) {
                header
                Divider().accessibilityHidden(true)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: PPSpace.lg) {
                        Text(context)
                            .font(HomeFont.bold(15))
                            .foregroundStyle(PPMarketplaceBagStyle.berry)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("pp.marketplace.filters.context")

                        if let draft = store.filterDraft {
                            ForEach(draft.groups, id: \.filterID) { group in
                                PPMarketplaceFilterChoices(
                                    group: group,
                                    options: store.filterOptions(for: group, in: draft),
                                    select: { value in
                                        store.selectFilterOption(groupID: group.filterID, value: value)
                                    }
                                )
                                .disabled(store.isReplacingContext)
                            }
                        }
                    }
                    .padding(.horizontal, PPSpace.screenMargin)
                    .padding(.vertical, PPSpace.base)

                    if inlineActions { actions }
                }
                if !inlineActions { actions }
            }
        }
        .background(Color.ppSurface.ignoresSafeArea())
        .environment(\.layoutDirection, store.isRightToLeft ? .rightToLeft : .leftToRight)
    }

    private var header: some View {
        HStack(spacing: PPSpace.sm) {
            Text(PPMarketplaceText.localized("marketplace_filter_results_title"))
                .font(HomeFont.black(22))
                .foregroundStyle(Color.ppTextPrimary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            Button(action: store.cancelFilterEditing) {
                Text(PPMarketplaceText.localized("Cancel"))
                    .font(HomeFont.bold(17))
                    .foregroundStyle(PPMarketplaceBagStyle.berry)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PPMarketplaceScaleButtonStyle())
            .accessibilityIdentifier("pp.marketplace.filters.cancel")
        }
        .padding(.horizontal, PPSpace.screenMargin)
        .padding(.top, PPSpace.base)
        .padding(.bottom, PPSpace.sm)
    }

    private var actions: some View {
        VStack(spacing: 0) {
            Divider().accessibilityHidden(true)
            Group {
                if dynamicTypeSize >= .xxLarge {
                    VStack(spacing: PPSpace.xs) {
                        applyButton
                        resetButton
                    }
                } else {
                    HStack(spacing: PPSpace.md) {
                        resetButton
                        applyButton
                    }
                }
            }
            .padding(.horizontal, PPSpace.screenMargin)
            .padding(.vertical, PPSpace.sm)
        }
        .buttonStyle(PPMarketplaceScaleButtonStyle())
    }

    private var resetButton: some View {
        let enabled = activeDraftCount > 0 && !store.isReplacingContext
        return Button(action: store.resetFilterDraft) {
            Text(PPMarketplaceText.localized("marketplace_reset"))
                .font(HomeFont.bold(16))
                .foregroundStyle(enabled ? Color.ppTextPrimary : Color.ppTextSecondary)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .disabled(!enabled)
        .accessibilityIdentifier("pp.marketplace.filters.reset")
    }

    private var applyButton: some View {
        let enabled = store.filterDraft != nil && !store.isReplacingContext
        return Button(action: store.applyFilterDraft) {
            HStack(spacing: PPSpace.sm) {
                if waitingForResults {
                    ProgressView().tint(.white)
                }
                Text(showsCount ? store.filterApplyTitle : PPMarketplaceText.localized("marketplace_apply_filters"))
                    .font(HomeFont.black(18))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(Color.white)
            .padding(.horizontal, PPSpace.md)
            .padding(.vertical, PPSpace.sm)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(PPMarketplaceBagStyle.action, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .opacity(enabled ? 1 : 0.55)
        }
        .disabled(!enabled)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(PPMarketplaceText.localized("marketplace_apply_filters"))
        .accessibilityValue(showsCount ? store.filterPreviewCountText : (
            waitingForResults ? PPMarketplaceText.localized("marketplace_refreshing") : ""
        ))
        .accessibilityHint(PPMarketplaceText.localized("marketplace_apply_filters_hint"))
        .accessibilityIdentifier("pp.marketplace.filters.apply")
    }
}

@available(iOS 15.0, *)
private struct PPMarketplaceFilterChoices: View {
    let group: PPFilterGroup
    let options: [PPFilterOption]
    let select: (Int) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        VStack(alignment: .leading, spacing: PPSpace.xs) {
            Text(group.title)
                .font(HomeFont.black(18))
                .foregroundStyle(Color.ppTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: PPSpace.xs) { choices }
            } else if #available(iOS 16.0, *) {
                PPMarketplaceChoiceRows { choices }
            } else {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 112), spacing: PPSpace.xs, alignment: .leading)],
                    alignment: .leading, spacing: PPSpace.xs
                ) { choices }
            }
        }
    }

    private var choices: some View {
        ForEach(options, id: \.value) { option in
            let selected = group.selectedValue == option.value
            Button {
                select(option.value)
            } label: {
                HStack(spacing: PPSpace.xs) {
                    Text(option.title)
                        .font(selected ? HomeFont.bold(16) : HomeFont.medium(16))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    if selected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 13, weight: .bold))
                            .accessibilityHidden(true)
                    }
                }
                .foregroundStyle(selected ? PPMarketplaceBagStyle.berry : Color.ppTextPrimary)
                .padding(.horizontal, PPSpace.md)
                .padding(.vertical, PPSpace.xs)
                .frame(minWidth: 44, maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : nil,
                       minHeight: 44, alignment: .leading)
                .background(
                    selected ? PPMarketplaceBagStyle.berry.opacity(0.10) : Color(uiColor: .quaternarySystemFill),
                    in: RoundedRectangle(cornerRadius: 13, style: .continuous)
                )
                .overlay {
                    if contrast == .increased {
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .strokeBorder(Color.ppTextPrimary, lineWidth: selected ? 2 : 1)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PPMarketplaceScaleButtonStyle())
            .accessibilityLabel(option.title)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("pp.marketplace.filters.\(group.filterID).\(option.value)")
        }
    }
}

/// Measure in logical order. SwiftUI mirrors placements for Arabic.
@available(iOS 16.0, *)
private struct PPMarketplaceChoiceRows: Layout {
    private func frames(in width: CGFloat, subviews: Subviews) -> [CGRect] {
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        return subviews.map { view in
            let ideal = view.sizeThatFits(.unspecified)
            let size = ideal.width > width
                ? view.sizeThatFits(ProposedViewSize(width: width, height: nil)) : ideal
            if x > 0 && x + size.width > width {
                y += rowHeight + PPSpace.xs
                x = 0
                rowHeight = 0
            }
            let frame = CGRect(origin: CGPoint(x: x, y: y), size: size)
            x += size.width + PPSpace.xs
            rowHeight = max(rowHeight, size.height)
            return frame
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let items = frames(in: max(1, width), subviews: subviews)
        let idealWidth = items.map(\.maxX).max() ?? 0
        return CGSize(width: width.isFinite ? width : idealWidth, height: items.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (index, frame) in frames(in: bounds.width, subviews: subviews).enumerated() {
            subviews[index].place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: frame.width, height: frame.height)
            )
        }
    }
}

// MARK: - Tactical Button Style
@available(iOS 15.0, *)
private struct PPMarketplaceScaleButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControlEnabled
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.scenePhase) private var scenePhase

    private var isMotionDisabled: Bool {
        reduceMotion || switchControlEnabled || voiceOverEnabled || scenePhase != .active
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(
                configuration.isPressed && !isMotionDisabled ? 0.97 : 1.0
            )
            .opacity(configuration.isPressed ? 0.90 : 1.0)
            .animation(isMotionDisabled ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

@available(iOS 15.0, *)
struct PPMarketplaceProviderSheet: View {
    @ObservedObject var store: PPMarketplaceDataViewStore

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControlEnabled
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.scenePhase) private var scenePhase

    private var isMotionDisabled: Bool {
        reduceMotion || switchControlEnabled || voiceOverEnabled || scenePhase != .active
    }

    var body: some View {
        VStack(spacing: 0) {
            navigationBar
                .zIndex(2)

            ScrollView(showsIndicators: false) {
                LazyVStack(spacing: PPSpace.sm) {
                    providerRow(
                        id: nil,
                        title: PPMarketplaceText.localized("marketplace_all_providers"),
                        photoURL: nil,
                        itemCount: store.unfilteredResultCount,
                        icon: "square.grid.2x2.fill"
                    )

                    ForEach(store.providerOptions, id: \.providerID) { provider in
                        providerRow(
                            id: provider.providerID,
                            title: provider.title,
                            photoURL: provider.photoURL,
                            itemCount: provider.itemCount,
                            icon: "storefront.fill"
                        )
                    }
                }
                .padding(.horizontal, PPSpace.screenMargin)
                .padding(.vertical, PPSpace.base)
            }
            .background(Color.ppMarketplaceCanvas.ignoresSafeArea())
        }
        .environment(
            \.layoutDirection,
            store.isRightToLeft ? .rightToLeft : .leftToRight
        )
    }

    private var navigationBar: some View {
        HStack(spacing: PPSpace.sm) {
            Button {
                store.dismissActiveSheet()
            } label: {
                Text(PPMarketplaceText.localized("Done"))
                    .font(HomeFont.bold(14))
                    .foregroundStyle(Color.ppMarketplaceTextPrimary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .frame(minWidth: 44, minHeight: 44)
                    .ppNavigationControlSurface()
            }
            .buttonStyle(.plain)

            Spacer(minLength: PPSpace.xs)

            Text(PPMarketplaceText.localized("marketplace_providers_title"))
                .font(HomeFont.bold(17))
                .foregroundStyle(Color.ppMarketplaceTextPrimary)
                .lineLimit(1)

            Spacer(minLength: PPSpace.xs)

            Color.clear
                .frame(width: 58, height: 44)
        }
        .padding(.horizontal, PPSpace.screenMargin)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background(
            Color.ppMarketplaceSurface
                .ignoresSafeArea(edges: .top)
                .overlay(Divider(), alignment: .bottom)
        )
    }

    private func providerRow(
        id: String?,
        title: String,
        photoURL: String?,
        itemCount: Int,
        icon: String
    ) -> some View {
        let selected = store.selectedProviderID == id
        return Button {
            store.selectProvider(id)
        } label: {
            HStack(spacing: PPSpace.md) {
                providerAvatar(title: title, photoURL: photoURL, icon: icon)

                VStack(alignment: .leading, spacing: PPSpace.xs) {
                    Text(title)
                        .font(HomeFont.headline())
                        .foregroundStyle(Color.ppMarketplaceTextPrimary)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .lineLimit(2)
                    Text(
                        PPMarketplaceText.formatted(
                            "marketplace_provider_items_format",
                            itemCount
                        )
                    )
                    .font(HomeFont.footnote())
                    .foregroundStyle(Color.ppMarketplaceTextSecondary)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                Spacer(minLength: PPSpace.sm)

                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(
                        selected
                            ? Color(uiColor: store.accentColor)
                            : Color.ppMarketplaceTextSecondary
                    )
                    .accessibilityHidden(true)
            }
            .padding(PPSpace.md)
            .frame(maxWidth: .infinity, minHeight: 72)
            .background(
                selected
                    ? Color(uiColor: store.accentColor).opacity(0.08)
                    : Color.ppMarketplaceSurface,
                in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous)
                    .strokeBorder(
                        selected
                            ? Color(uiColor: store.accentColor).opacity(0.68)
                            : Color.ppMarketplaceSeparator.opacity(0.32),
                        lineWidth: selected ? 1.5 : 1
                    )
            }
            .contentShape(
                RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous)
            )
            .animation(
                isMotionDisabled ? nil : .spring(response: 0.24, dampingFraction: 0.86),
                value: selected
            )
        }
        .buttonStyle(PPMarketplaceScaleButtonStyle())
        .accessibilityValue(
            selected
                ? PPMarketplaceText.localized("marketplace_selected")
                : PPMarketplaceText.localized("marketplace_not_selected")
        )
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func providerAvatar(
        title: String,
        photoURL: String?,
        icon: String
    ) -> some View {
        ZStack {
            Color(uiColor: store.accentColor).opacity(0.10)
            if let photoURL, !photoURL.isEmpty {
                AppRemoteImage(
                    urlString: photoURL,
                    cacheKey: "pp.marketplace.provider.\(photoURL)",
                    displaySize: CGSize(width: 96, height: 96),
                    contentMode: .fill,
                    showsRetryAction: false
                ) {
                    PPPeekabooAvatar(name: title)
                } failurePlaceholder: {
                    Image(systemName: icon)
                        .font(.system(size: 19, weight: .bold))
                        .foregroundStyle(Color(uiColor: store.accentColor))
                }
            } else {
                Image(systemName: icon)
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(Color(uiColor: store.accentColor))
            }
        }
        .frame(width: 48, height: 48)
        .clipShape(Circle())
        .overlay {
            Circle()
                .strokeBorder(Color.ppMarketplaceSeparator.opacity(0.16), lineWidth: 1)
        }
        .accessibilityHidden(true)
    }
}
